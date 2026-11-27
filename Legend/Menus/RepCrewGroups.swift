//
//  RepCrewGroups.swift
//  Legend
//
//  Merge blueprint 1.1 (amber C-003): read Rep Crew's groups into Legend's Groups, READ-ONLY.
//  REM: Michael 2026-11-27: "its supposed to be read only for crew rep for you to write to legend app" · "you are wiring
//  REM: everyting into rep crews icloud container above where smitty can see today so your guys edits dont effect smittys
//  REM: app useage today". This file only queries; it never saves or deletes. Joining a Rep Crew group from Legend is
//  REM: blueprint 1.5, not here, so a Rep Crew group's page shows no Join button yet.
//  REM: How Rep Crew stores a group (Rep Crew/Rep Crew/Groups.swift:11-21): a CrewMessage named group.<UUID> on board
//  REM: "groups", kind "group", details as JSON in `text`; it counts only when its creator is the senderID it names.
//  REM: Belonging = Membership (crewID = the group's ID). Banner/avatar = CrewPhoto on board groupbanner.<id> /
//  REM: groupavatar.<id>, honored only from the leader. A coach hides a group with a MessageRemoval on board "groups";
//  REM: it counts when the leader, a coach (CoachGrant written by him) or he wrote it (Rep Crew GodMode.swift:54-71).
//  REM: Same rules here, so Legend shows exactly the groups Rep Crew shows.
//

import CloudKit
import SwiftUI

@MainActor
final class RepCrewGroups: ObservableObject {
    static let shared = RepCrewGroups()

    /// Every Rep Crew group Rep Crew itself would list, as Legend conferences.
    @Published private(set) var conferences: [Conference] = []
    /// The Rep Crew groups this iCloud account belongs to (their Rep Crew IDs, group.<UUID>).
    @Published private(set) var mine: Set<String> = []
    /// Member names per group, read when a group's page opens.
    @Published private(set) var members: [String: [String]] = [:]

    /// Him (Rep Crew GodMode.ids; the same ID as LegendSeal.developerID).
    private static let owner = "_9c345d5e0487de171f04792dc4b88366"   // LegendSeal.developerID (not on tvOS)
    private static let groupsBoard = "groups"
    private var db: CKDatabase { SharedChallenges.space }
    private var myID: String?
    /// This iCloud account's ID in Rep Crew's container, for "am I this group's leader?".
    @Published private(set) var myCrewID: String?
    /// Blueprint 1.4 / 2.1: each group's working weekdays (Calendar 1 = Sunday … 7), from its leader's GroupSettings.
    /// A group with no settings works every day.
    @Published private(set) var schedules: [String: Set<Int>] = [:]
    /// Blueprint 3.5: groups whose leader turned the group leaderboard on (off by default).
    @Published private(set) var leaderboards: Set<String> = []
    /// group ID → member ID → name, read with the members.
    @Published private(set) var memberIDs: [String: [String: String]] = [:]

    private func writer(of record: CKRecord) -> String? {
        guard let name = record.creatorUserRecordID?.recordName else { return nil }
        return name == CKCurrentUserDefaultName ? myID : name
    }

    private struct Details: Decodable {
        var name = ""
        var about = ""
        var theme: String?
        var font: String?
        var challengeIDs: [String]?
    }

    func refresh() async {
        myID = await SharedChallenges.crewKey()
        myCrewID = myID
        // Coaches: CoachGrants he wrote (Rep Crew GodMode.loadCoaches).
        var coaches: Set<String> = [Self.owner]
        if let (results, _) = try? await db.records(matching: CKQuery(recordType: RepCrewReadOnly.coachGrant, predicate: NSPredicate(value: true)),
                                                    resultsLimit: 200) {
            for record in results.compactMap({ try? $0.1.get() }) where writer(of: record) == Self.owner {
                if let id = record["coachID"] as? String { coaches.insert(id) }
            }
        }
        let groupsQuery = CKQuery(recordType: RepCrewReadOnly.crewMessage, predicate: NSPredicate(format: "crewID == %@", Self.groupsBoard))
        guard let (results, _) = try? await db.records(matching: groupsQuery, resultsLimit: 300) else { return }
        let records = results.compactMap { try? $0.1.get() }
        // Removals by a coach or him hide a group (a group's own leader can't be told apart before the group is read).
        var removed: Set<String> = []
        let removalQuery = CKQuery(recordType: RepCrewReadOnly.messageRemoval, predicate: NSPredicate(format: "crewID == %@", Self.groupsBoard))
        if let (removals, _) = try? await db.records(matching: removalQuery) {
            for record in removals.compactMap({ try? $0.1.get() }) {
                guard let id = record["messageID"] as? String else { continue }
                let by = writer(of: record)
                let leader = records.first { $0.recordID.recordName == id }?["senderID"] as? String
                if let by, coaches.contains(by) || by == leader { removed.insert(id) }
            }
        }
        conferences = records.compactMap { record -> Conference? in
            let id = record.recordID.recordName
            guard record["kind"] as? String == "group", let leader = record["senderID"] as? String, writer(of: record) == leader,
                  !removed.contains(id), id.hasPrefix("group."), let uuid = UUID(uuidString: String(id.dropFirst("group.".count))),
                  let text = record["text"] as? String, let details = try? JSONDecoder().decode(Details.self, from: Data(text.utf8))
            else { return nil }
            var conference = Conference()
            conference.id = uuid
            conference.name = details.name
            conference.about = details.about
            conference.icon = "person.3.fill"
            conference.theme = details.theme      // Same theme and font names in both apps (olive, ocean, …).
            conference.font = details.font
            conference.created = record.creationDate
            conference.repCrewGroupID = id
            conference.leaderID = leader
            conference.leaderName = record["senderName"] as? String ?? "Crew leader"
            conference.challengeIDs = details.challengeIDs ?? []
            return conference
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        await loadSettings()
        await loadPlans()
        // The groups I'm in: my Membership records whose crewID is a group (Rep Crew myGroups()).
        if let myID {
            let mineQuery = CKQuery(recordType: RepCrewReadOnly.membership, predicate: NSPredicate(format: "memberID == %@", myID))
            if let (results, _) = try? await db.records(matching: mineQuery, resultsLimit: 300) {
                mine = Set(results.compactMap { try? $0.1.get() }.compactMap { $0["crewID"] as? String }.filter { $0.hasPrefix("group.") })
            }
            mine.formUnion(await joinApprovedGroups(myID))   // Blueprint 5.7
        }
    }

    // MARK: Asking to join a group (blueprint 5.7)
    // REM: amber D-008: a member asks to join a (harder) group and THAT GROUP'S LEADER approves or declines, not the Sysop.
    // REM: Rep Crew's pattern (Rep Crew/Groups.swift:262-299) in Legend-only types, so Smitty's Membership records are
    // REM: never written:
    // REM:   LegendJoinRequest join.<group>.<member>        written by the member (leaderID = the group's leader)
    // REM:   LegendCrewMessage groupjoin.<group>.<member>   the leader's answer: kind "welcome" (approve) notifies the
    // REM:                                                  member (AskToJoin.subscribeToJoins); "groupJoinDeclined" says no
    // REM:   LegendMembership  <group>.<member>             written by the member once approved, so lists include them
    // REM: Each counts only from its rightful writer (CloudKit's creator). A Legend membership counts only while the
    // REM: leader's latest answer for that member is an approval.

    static let approved = "welcome"
    static let declined = "groupJoinDeclined"

    /// The groups whose leader approved me. Writes my membership for any approval I haven't joined yet (I asked, so
    /// joining on the yes is what I asked for).
    private func joinApprovedGroups(_ myID: String) async -> Set<String> {
        let query = CKQuery(recordType: LegendTypes.crewMessage, predicate: NSPredicate(format: "toID == %@ AND kind == %@", myID, Self.approved))
        guard let (results, _) = try? await db.records(matching: query, resultsLimit: 200) else { return [] }
        let groups = Set(results.compactMap { try? $0.1.get() }.compactMap { record -> String? in
            guard let groupID = record["crewID"] as? String, groupID.hasPrefix("group."),
                  record.recordID.recordName == "groupjoin.\(groupID).\(myID)",
                  let leader = conferences.first(where: { $0.repCrewGroupID == groupID })?.leaderID,
                  writer(of: record) == leader else { return nil }
            return groupID
        })
        let mineQuery = CKQuery(recordType: LegendTypes.membership, predicate: NSPredicate(format: "memberID == %@", myID))
        let have = Set(((try? await db.records(matching: mineQuery, resultsLimit: 300))?.0 ?? [])
            .compactMap { try? $0.1.get() }.filter { writer(of: $0) == myID }.compactMap { $0["crewID"] as? String })
        let name = UserDefaults.standard.string(forKey: CrewReplies.senderNameKey) ?? "Crew member"
        let missing = groups.subtracting(have).map { groupID -> CKRecord in
            let record = CKRecord(recordType: LegendTypes.membership, recordID: CKRecord.ID(recordName: "\(groupID).\(myID)"))
            record["crewID"] = groupID
            record["memberID"] = myID
            record["name"] = name
            record["leaderID"] = conferences.first { $0.repCrewGroupID == groupID }?.leaderID
            record["crewNumber"] = 0
            return record
        }
        if !missing.isEmpty { _ = try? await db.modifyRecords(saving: missing, deleting: [], savePolicy: .allKeys) }
        return groups
    }

    /// Legend members of a group: their own LegendMembership, while the leader's latest answer for them is a yes.
    private func legendMembers(_ groupID: String) async -> [String: String] {
        guard let leader = conferences.first(where: { $0.repCrewGroupID == groupID })?.leaderID else { return [:] }
        let answers = CKQuery(recordType: LegendTypes.crewMessage, predicate: NSPredicate(format: "crewID == %@ AND kind == %@", groupID, Self.approved))
        let yes = Set(((try? await db.records(matching: answers, resultsLimit: 300))?.0 ?? []).compactMap { try? $0.1.get() }
            .filter { writer(of: $0) == leader }.compactMap { $0["toID"] as? String })
        guard !yes.isEmpty else { return [:] }
        let query = CKQuery(recordType: LegendTypes.membership, predicate: NSPredicate(format: "crewID == %@", groupID))
        var found: [String: String] = [:]
        for record in ((try? await db.records(matching: query, resultsLimit: 300))?.0 ?? []).compactMap({ try? $0.1.get() }) {
            if let id = record["memberID"] as? String, writer(of: record) == id, yes.contains(id) {
                found[id] = record["name"] as? String ?? "Crew member"
            }
        }
        return found
    }

    struct GroupJoinRequest: Identifiable {
        let id: String
        let requesterID: String
        let name: String
    }

    enum JoinStanding { case canAsk, asked, declined }

    /// Me, on a group I'm not in.
    func joinStanding(_ groupID: String) async -> JoinStanding {
        guard let myID else { return .canAsk }
        let request = try? await db.record(for: CKRecord.ID(recordName: "join.\(groupID).\(myID)"))
        let answer = try? await db.record(for: CKRecord.ID(recordName: "groupjoin.\(groupID).\(myID)"))
        guard let request, writer(of: request) == myID else { return .canAsk }
        let leader = conferences.first { $0.repCrewGroupID == groupID }?.leaderID
        if let answer, writer(of: answer) == leader, answer["kind"] as? String == Self.declined,
           (answer["sentAt"] as? Date ?? .distantPast) >= (request["requestedAt"] as? Date ?? .distantPast) { return .declined }
        return .asked
    }

    /// Asking again replaces the first ask.
    func askToJoin(_ conference: Conference, name: String) async throws {
        guard let myID, let groupID = conference.repCrewGroupID, let leader = conference.leaderID, leader != myID else { return }
        let id = CKRecord.ID(recordName: "join.\(groupID).\(myID)")
        let record = (try? await db.record(for: id)) ?? CKRecord(recordType: LegendTypes.joinRequest, recordID: id)
        record["crewID"] = groupID
        record["leaderID"] = leader
        record["requesterID"] = myID
        record["name"] = name
        record["crewNumber"] = 0
        record["title"] = conference.name
        record["requestedAt"] = Date.now
        _ = try await db.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    /// Leader: asks not answered since they were made, from people not already in.
    func joinRequests(_ groupID: String) async -> [GroupJoinRequest] {
        guard let myID, conferences.first(where: { $0.repCrewGroupID == groupID })?.leaderID == myID else { return [] }
        let query = CKQuery(recordType: LegendTypes.joinRequest, predicate: NSPredicate(format: "crewID == %@", groupID))
        guard let (results, _) = try? await db.records(matching: query, resultsLimit: 200) else { return [] }
        let inGroup = Set((memberIDs[groupID] ?? [:]).keys)
        let answers = CKQuery(recordType: LegendTypes.crewMessage, predicate: NSPredicate(format: "crewID == %@ AND senderID == %@", groupID, myID))
        var answeredAt: [String: Date] = [:]
        for record in ((try? await db.records(matching: answers, resultsLimit: 300))?.0 ?? []).compactMap({ try? $0.1.get() })
            where writer(of: record) == myID {
            if let to = record["toID"] as? String { answeredAt[to] = record["sentAt"] as? Date ?? .distantPast }
        }
        return results.compactMap { try? $0.1.get() }.compactMap { record in
            guard let id = record["requesterID"] as? String, writer(of: record) == id, !inGroup.contains(id),
                  (record["requestedAt"] as? Date ?? .distantPast) > (answeredAt[id] ?? .distantPast) else { return nil }
            return GroupJoinRequest(id: record.recordID.recordName, requesterID: id, name: record["name"] as? String ?? "Crew member")
        }
    }

    /// Leader: Approve or Decline. Approve notifies the member, who is then in.
    func answer(_ request: GroupJoinRequest, groupID: String, approve: Bool, leaderName: String) async throws {
        guard let myID, let conference = conferences.first(where: { $0.repCrewGroupID == groupID }), conference.leaderID == myID else { return }
        let id = CKRecord.ID(recordName: "groupjoin.\(groupID).\(request.requesterID)")
        let record = (try? await db.record(for: id)) ?? CKRecord(recordType: LegendTypes.crewMessage, recordID: id)
        record["crewID"] = groupID
        record["kind"] = approve ? Self.approved : Self.declined
        record["senderID"] = myID
        record["senderName"] = leaderName
        record["toID"] = request.requesterID
        record["sentAt"] = Date.now
        record["title"] = approve ? "👥 You're in \(conference.name)" : "👥 \(conference.name)"
        record["text"] = approve ? "\(leaderName) approved your ask to join \(conference.name)."
                                 : "\(leaderName) didn't approve your ask to join \(conference.name) this time."
        _ = try await db.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    // MARK: Group settings (blueprint 1.4)
    // REM: Smitty's group records can't be edited by Legend (B-001), so everything Legend adds to a group lives in a new
    // REM: GroupSettings record, named groupsettings.<group ID>, created by the group's leader. It counts only when the
    // REM: group's leader wrote it (CloudKit's creator), the same rule Rep Crew uses for a group's photos.

    private static func settingsID(_ groupID: String) -> CKRecord.ID { CKRecord.ID(recordName: "groupsettings.\(groupID)") }

    func loadSettings() async {
        let query = CKQuery(recordType: LegendTypes.groupSettings, predicate: NSPredicate(value: true))
        guard let (results, _) = try? await db.records(matching: query, resultsLimit: 300) else { return }
        var found: [String: Set<Int>] = [:]
        var boards: Set<String> = []
        for record in results.compactMap({ try? $0.1.get() }) {
            guard let groupID = record["groupID"] as? String,
                  let leader = conferences.first(where: { $0.repCrewGroupID == groupID })?.leaderID,
                  writer(of: record) == leader else { continue }
            found[groupID] = Set((record["weekdays"] as? [Int] ?? []).filter { (1...7).contains($0) })
            if (record["leaderboard"] as? Int ?? 0) == 1 { boards.insert(groupID) }
        }
        schedules = found
        leaderboards = boards
    }

    /// The weekdays a group works; every day when its leader hasn't set any.
    func schedule(_ groupID: String) -> Set<Int> {
        let days = schedules[groupID] ?? []
        return days.isEmpty ? Set(1...7) : days
    }

    /// Leader only. Saves the group's working weekdays (at least one).
    func saveSchedule(_ groupID: String, weekdays: Set<Int>) async throws {
        guard let myID, conferences.first(where: { $0.repCrewGroupID == groupID })?.leaderID == myID, !weekdays.isEmpty else { return }
        let id = Self.settingsID(groupID)
        let record = (try? await db.record(for: id)) ?? CKRecord(recordType: LegendTypes.groupSettings, recordID: id)
        record["groupID"] = groupID
        record["leaderID"] = myID
        record["weekdays"] = weekdays.sorted()
        record["updatedAt"] = Date.now
        _ = try await db.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        schedules[groupID] = weekdays
    }

    // MARK: Day plans (blueprint 2.2 / 2.3)
    // REM: blueprint 2.2 (C-002, C-007): the leader posts a different workout per date (dayplan.<group>.<YYYY-MM-DD>).
    // REM: My Week stays personal (MyWeek.swift REM: "your week never changes the leader's challenge"): a plan shows
    // REM: BESIDE a member's own challenges, never replacing them. 2.3: the leader plans the week from one screen.

    struct DayPlan: Equatable {
        var title = ""
        var exercises = ""
        var isEmpty: Bool { title.trimmingCharacters(in: .whitespaces).isEmpty && exercises.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// group ID → date (YYYY-MM-DD) → plan, from this week's Sunday on.
    @Published private(set) var plans: [String: [String: DayPlan]] = [:]

    static func dayKey(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// The date of `weekday` (1 = Sunday) in the week `offset` weeks from this one.
    static func date(weekday: Int, weekOffset: Int = 0) -> Date {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let sunday = calendar.date(byAdding: .day, value: 1 - calendar.component(.weekday, from: start), to: start) ?? start
        return calendar.date(byAdding: .day, value: (weekday - 1) + 7 * weekOffset, to: sunday) ?? sunday
    }

    func loadPlans() async {
        let from = Self.dayKey(Self.date(weekday: 1))
        let query = CKQuery(recordType: LegendTypes.dayPlan, predicate: NSPredicate(format: "date >= %@", from))
        guard let (results, _) = try? await db.records(matching: query, resultsLimit: 400) else { return }
        var found: [String: [String: DayPlan]] = [:]
        for record in results.compactMap({ try? $0.1.get() }) {
            guard let groupID = record["groupID"] as? String, let date = record["date"] as? String,
                  let leader = conferences.first(where: { $0.repCrewGroupID == groupID })?.leaderID,
                  writer(of: record) == leader else { continue }
            found[groupID, default: [:]][date] = DayPlan(title: record["title"] as? String ?? "", exercises: record["exercises"] as? String ?? "")
        }
        plans = found
    }

    func plan(_ groupID: String, on date: Date) -> DayPlan? {
        plans[groupID]?[Self.dayKey(date)].flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Leader only. Posts (or clears, when empty) the group's plan for one date.
    func savePlan(_ groupID: String, date: Date, plan: DayPlan) async throws {
        guard let myID, conferences.first(where: { $0.repCrewGroupID == groupID })?.leaderID == myID else { return }
        let key = Self.dayKey(date)
        let id = CKRecord.ID(recordName: "dayplan.\(groupID).\(key)")
        let record = (try? await db.record(for: id)) ?? CKRecord(recordType: LegendTypes.dayPlan, recordID: id)
        record["groupID"] = groupID
        record["date"] = key
        record["leaderID"] = myID
        record["title"] = plan.title
        record["exercises"] = plan.exercises
        record["updatedAt"] = Date.now
        _ = try await db.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        plans[groupID, default: [:]][key] = plan
    }

    /// Leader only (blueprint 3.5). Turns the group leaderboard on or off; keeps the schedule as it is.
    func saveLeaderboard(_ groupID: String, on: Bool) async throws {
        guard let myID, conferences.first(where: { $0.repCrewGroupID == groupID })?.leaderID == myID else { return }
        let id = Self.settingsID(groupID)
        let record = (try? await db.record(for: id)) ?? CKRecord(recordType: LegendTypes.groupSettings, recordID: id)
        record["groupID"] = groupID
        record["leaderID"] = myID
        record["leaderboard"] = on ? 1 : 0
        record["updatedAt"] = Date.now
        _ = try await db.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        if on { leaderboards.insert(groupID) } else { leaderboards.remove(groupID) }
    }

    /// Who's in a group: Memberships each person wrote for themselves (Rep Crew groupMembers()).
    func loadMembers(_ groupID: String) async {
        let query = CKQuery(recordType: RepCrewReadOnly.membership, predicate: NSPredicate(format: "crewID == %@", groupID))
        guard let (results, _) = try? await db.records(matching: query, resultsLimit: 300) else { return }
        let records = results.compactMap { try? $0.1.get() }
        var ids: [String: String] = [:]
        for record in records {
            if let id = record["memberID"] as? String, writer(of: record) == id { ids[id] = record["name"] as? String ?? "Crew member" }
        }
        for (id, name) in await legendMembers(groupID) where ids[id] == nil { ids[id] = name }   // Blueprint 5.7
        memberIDs[groupID] = ids
        members[groupID] = ids.map { id, name in id == myID ? "\(name) (you)" : name }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// Blueprint 1.2: a group's challenges, read from Rep Crew's own CrewChallenge records (by the IDs in its details),
    /// in the group's order. Read-only: these are Smitty's records.
    @Published private(set) var challenges: [String: [SharedChallenge]] = [:]

    func loadChallenges(_ conference: Conference) async {
        guard let groupID = conference.repCrewGroupID, let ids = conference.challengeIDs, !ids.isEmpty,
              let crewKey = await SharedChallenges.crewKey() else {
            if let groupID = conference.repCrewGroupID { challenges[groupID] = [] }
            return
        }
        guard let found = try? await db.records(for: ids.map { CKRecord.ID(recordName: $0) }) else { return }
        challenges[groupID] = ids.compactMap { id in
            guard let record = try? found[CKRecord.ID(recordName: id)]?.get(), record.recordType == RepCrewReadOnly.crewChallenge
            else { return nil }
            return SharedChallenges.shared(from: record, crewKey: crewKey)
        }
    }

    /// A group's newest banner ("groupbanner.<id>") or avatar ("groupavatar.<id>"), only if its leader posted it.
    func photo(_ board: String) async -> Data? {
        let groupID = board.replacingOccurrences(of: "groupbanner.", with: "").replacingOccurrences(of: "groupavatar.", with: "")
        guard let leader = conferences.first(where: { $0.repCrewGroupID == groupID })?.leaderID else { return nil }
        let query = CKQuery(recordType: RepCrewReadOnly.crewPhoto, predicate: NSPredicate(format: "crewID == %@", board))
        guard let (results, _) = try? await db.records(matching: query, resultsLimit: 20) else { return nil }
        let newest = results.compactMap { try? $0.1.get() }.filter { writer(of: $0) == leader }
            .max { ($0["takenAt"] as? Date ?? .distantPast) < ($1["takenAt"] as? Date ?? .distantPast) }
        let key = board.hasPrefix("groupavatar.") ? "thumb" : "image"
        guard let url = (newest?[key] as? CKAsset)?.fileURL else { return nil }
        return try? Data(contentsOf: url)
    }
}

extension Conference {
    /// A group that lives in Rep Crew (read-only in Legend until blueprint 1.5).
    var isRepCrewGroup: Bool { repCrewGroupID != nil }
}
