//
//  SharedChallenges.swift
//  Legend
//
//  Public and private challenges: every challenge you start goes to the board's public iCloud space, and a public one
//  shows to everyone on the board with its board of today's reps.
//
//  REM: amber 214 (checklist #4, Rep Crew 0bf1bc5 + b1ae23c). Settled 2026-11-08: Rep Crew's features merge into Legend,
//  REM: "legend bbs is the tie breaker". Rep Crew's words, his 2026-10-22: "i want the crew that have access to the app see
//  REM: all of the challenges where they can see other crew members status" · "the crew is the app downloader". So in Legend
//  REM: everyone on the board sees every public challenge. Private ones are still written (flag 0) so Ask to Join (215)
//  REM: and invitations can find them, but they stay off everyone's list.
//  REM: The board ranks by TODAY's reps with no place labels (his Rep Crew design, 2026-10-22: "i would imply the ranking
//  REM: and not be explicit"), fresh every morning, so an underdog's good day still shows.
//
//  Public database of REP CREW's container, iCloud.com.accountability.dailyrepcrew. REM: his word 2026-11-08 21:1x: "keep
//  using rep crews icloud container". So Legend and Rep Crew share one list of challenges and boards, its CrewChallenge
//  and Progress types are already in Production (no deploy), and nothing moves when the work goes back to Rep Crew.
//  IDs here are your iCloud user record name in that container (crewKey). REM: merge blueprint 0.7 (D-011), 2026-11-27:
//  since the board moved into this same container (0.3), that IS your Legend board key — one ID per person.
//  Rep Crew's own record shapes:
//    CrewChallenge  name = crewID              title, startDay (yyyy-MM-dd), days, goals (JSON), leaderID, leaderName,
//                                              endsAt, isPublic (0/1). Only its leader made it (checked by creator).
//    Progress       name = crewID.memberID.day crewID, memberID, name, dayNumber, reps, complete (0/1). Only its member
//                                              made it (checked by creator).
//  REM: 0.7: blocks and hides (Session.hidden) now filter these lists: a hidden person's public challenge and board row
//  REM: don't show. (Before the move their keys came from two containers and couldn't be matched.)
//

import CloudKit
import Foundation

/// A challenge as everyone on the board sees it.
struct SharedChallenge: Identifiable, Hashable {
    struct Goal: Codable, Hashable {
        var name: String
        var target: Int
        var unit: String? = nil
    }

    let id: String
    let title: String
    let startDate: Date
    let days: Int
    let goals: [Goal]
    let leaderID: String
    let leaderName: String
    let isPublic: Bool
    /// When it was first shared (CloudKit's creation date), for the sign-in routine's New Challenges (GV-128).
    var created: Date? = nil

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    /// Day 1, 2, 3… today, or nil before it starts or after it ends.
    var dayNumber: Int? {
        let cal = Calendar.current
        guard let offset = cal.dateComponents([.day], from: startDate, to: cal.startOfDay(for: .now)).day,
              offset >= 0, offset < days else { return nil }
        return offset + 1
    }

    var status: String {
        if let day = dayNumber { return "Day \(day) of \(days)" }
        return "Starts \(startDate.formatted(.dateTime.month(.abbreviated).day()))"
    }

    var goalsText: String {
        goals.map { goal in
            let unit = ExerciseUnit(stored: goal.unit)
            return "\(unit.label(goal.target)) of \(goal.name)"
        }.joined(separator: " and ") + " a day for \(days) days"
    }
    /// REM: amber 228 (Rep Crew df5bcd6): what the board counts in — the one unit, or reps when they differ.
    var sharedUnit: ExerciseUnit {
        let units = Set(goals.map { ExerciseUnit(stored: $0.unit) })
        return units.count == 1 ? units.first! : .reps
    }

    /// Every exercise's daily goal added up, for "50 reps to go" on each board row. Nil when the exercises count in
    /// different units: 10,000 steps plus 50 push-ups isn't a number anyone can use.
    var dailyTotal: Int? {
        Set(goals.map { ExerciseUnit(stored: $0.unit) }).count == 1 ? goals.reduce(0) { $0 + $1.target } : nil
    }
}

/// One person's line on a challenge's board today.
struct Standing: Identifiable {
    let id: String
    var name: String
    var reps = 0
    var complete = false
    /// Matched Health minutes and calories today, when that member shares them (amber 238).
    var minutes = 0
    var calories = 0
    /// The leader banned them (amber 267, ChallengeBans.swift): the board shows "Disqualified".
    var disqualified = false
}

enum SharedChallenges {
    static let containerID = "iCloud.com.accountability.dailyrepcrew"
    /// Rep Crew's public TestFlight link (Rep Crew Invite.builtInTestFlight; fluharty.me/support/repcrew).
    static let installLink = "https://testflight.apple.com/join/twgbfqUS"
    private static let container = CKContainer(identifier: containerID)
    static var space: CKDatabase { container.publicCloudDatabase }

    /// Everyone you blocked or who blocked you (Session.hidden), kept here by Session so these lists can skip them.
    @MainActor static var hiddenKeys: Set<String> = []

    /// Your iCloud user record name in Rep Crew's container; nil when iCloud isn't signed in.
    static func crewKey() async -> String? {
        guard (try? await container.accountStatus()) == .available else { return nil }
        let key = try? await container.userRecordID().recordName
        // Kept so screens can tell "yours" without waiting on iCloud (amber 225's Archive button).
        if let key { UserDefaults.standard.set(key, forKey: "crewKey") }
        return key
    }

    private static func day(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    private static func date(_ day: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// CloudKit names your own records' creator "__defaultOwner__" instead of your key.
    static func creator(of record: CKRecord, crewKey: String) -> String? {
        guard let name = record.creatorUserRecordID?.recordName else { return nil }
        return name == CKCurrentUserDefaultName ? crewKey : name
    }

    // MARK: Yours

    /// Puts a challenge you started in the public space, or brings its public/private flag up to date.
    /// A challenge someone else leads (joined, 215) is never written here.
    @MainActor static func publish(_ challenge: Challenge, crewKey: String, handle: String) async {
        guard challenge.leaderID.isEmpty || challenge.leaderID == crewKey, !challenge.isFinished else { return }
        if challenge.crewID.isEmpty { challenge.crewID = UUID().uuidString }
        if challenge.leaderID.isEmpty { challenge.leaderID = crewKey }
        let goals = challenge.sortedGoals.map { SharedChallenge.Goal(name: $0.name, target: $0.dailyTarget, unit: $0.unit.rawValue) }
        let id = CKRecord.ID(recordName: challenge.crewID)
        let record = (try? await space.record(for: id)) ?? CKRecord(recordType: LegendTypes.crewChallenge, recordID: id)
        record["title"] = challenge.title
        record["startDay"] = day(challenge.startDate)
        record["days"] = challenge.days
        record["goals"] = String(decoding: (try? JSONEncoder().encode(goals)) ?? Data(), as: UTF8.self)
        record["leaderID"] = crewKey
        record["leaderName"] = handle
        record["endsAt"] = Calendar.current.date(byAdding: .day, value: challenge.days, to: challenge.startDate)
        record["isPublic"] = challenge.isPublic ? 1 : 0
        _ = try? await space.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// Members' copies take the leader's unit and daily goal, exercise by exercise in order (matched by name).
    /// REM: checklist #11 (Rep Crew e5dcea4 GoalSync), his "yes build both in legend" 2026-11-27 21:5x. Reads only; a
    /// REM: record counts only when its creator is the challenge's leader. Your own challenges are the source, left alone.
    @MainActor static func followLeaders(_ challenges: [Challenge], crewKey: String) async {
        let joined = challenges.filter { !$0.crewID.isEmpty && !$0.leaderID.isEmpty && $0.leaderID != crewKey && !$0.isFinished }
        guard !joined.isEmpty,
              let found = try? await space.records(for: joined.map { CKRecord.ID(recordName: $0.crewID) }) else { return }
        var changed = false
        for challenge in joined {
            guard case .success(let record)? = found[CKRecord.ID(recordName: challenge.crewID)],
                  let leaders = shared(from: record, crewKey: crewKey), leaders.leaderID == challenge.leaderID else { continue }
            for (goal, lead) in zip(challenge.sortedGoals, leaders.goals) where goal.name == lead.name {
                let unit = ExerciseUnit(stored: lead.unit)
                if goal.unit != unit { goal.unit = unit; changed = true }
                if lead.target > 0, goal.dailyTarget != lead.target { goal.dailyTarget = lead.target; changed = true }
            }
        }
        if changed { try? joined.first?.modelContext?.save() }
    }

    /// Takes a deleted challenge off everyone's list. Only its leader can.
    static func unpublish(crewID: String) async {
        guard !crewID.isEmpty else { return }
        _ = try? await space.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: crewID)])
    }

    /// Today's total on a shared challenge goes to its board. Saving the same name again replaces it.
    @MainActor static func postProgress(_ challenge: Challenge, crewKey: String, handle: String) async {
        guard !challenge.crewID.isEmpty, let day = challenge.dayNumber() else { return }
        let reps = challenge.allGoals.reduce(0) { $0 + $1.total(on: .now) }
        // REM: amber 217: a rebuilt challenge may not know today's split; never post lower than the board already has.
        guard !(day == challenge.restoredDay && reps < challenge.restoredRepsToday) else { return }
        let record = CKRecord(recordType: LegendTypes.progress, recordID: CKRecord.ID(recordName: "\(challenge.crewID).\(crewKey).\(day)"))
        record["crewID"] = challenge.crewID
        record["memberID"] = crewKey
        record["name"] = handle
        record["dayNumber"] = day
        record["reps"] = reps
        record["complete"] = challenge.isComplete(on: .now) ? 1 : 0
        // REM: amber 238 (Rep Crew Leaderboard.swift): matched Health minutes and calories go to the board only when you
        // REM: switched sharing on; off, they are written as 0. Progress.minutes / .calories are in Rep Crew's Production.
        let share = HealthShare.isOn
        record["minutes"] = share ? challenge.healthMinutesToday : 0
        record["calories"] = share ? challenge.healthCaloriesToday : 0
        _ = try? await space.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        await announceFinished(challenge, day: day, crewKey: crewKey, handle: handle)
    }

    /// REM: amber 279 (checklist #69, Rep Crew 2a27eb1), from the original call: "James completed his daily challenge" goes
    /// REM: to the crew. Once per challenge day, the first time every goal is met; an undo and redo doesn't resend.
    @MainActor private static func announceFinished(_ challenge: Challenge, day: Int, crewKey: String, handle: String) async {
        guard challenge.isComplete(on: .now) else { return }
        let key = "legend-finished.\(challenge.crewID).\(day)"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let goals = challenge.sortedGoals.map { "\($0.dailyTarget) \($0.name.lowercased())" }.joined(separator: " and ")
        if await sendMessage("Finished today: \(goals). Day \(day) of \(challenge.days).", crewID: challenge.crewID,
                             kind: .finished, senderName: handle.isEmpty ? "A member" : handle, crewKey: crewKey) {
            UserDefaults.standard.set(true, forKey: key)
        }
    }

    // MARK: Everyone's

    /// Every public challenge running or about to start, Rep Crew's included.
    static func publicChallenges(crewKey: String) async -> [SharedChallenge] {
        let query = CKQuery(recordType: LegendTypes.crewChallenge, predicate: NSPredicate(format: "endsAt > %@", Date.now as NSDate))
        guard let (results, _) = try? await space.records(matching: query, resultsLimit: 200) else { return [] }
        let hidden = await MainActor.run { hiddenKeys }
        return results.compactMap { try? $0.1.get() }.compactMap { record -> SharedChallenge? in
            guard (record["isPublic"] as? Int ?? 1) != 0, let shared = shared(from: record, crewKey: crewKey),
                  !hidden.contains(shared.leaderID) else { return nil }
            return shared
        }
        .sorted { $0.startDate > $1.startDate }
    }

    static func shared(from record: CKRecord, crewKey: String) -> SharedChallenge? {
        guard let leader = record["leaderID"] as? String, creator(of: record, crewKey: crewKey) == leader,
              let title = record["title"] as? String,
              let start = (record["startDay"] as? String).flatMap(date),
              let days = record["days"] as? Int else { return nil }
        let goals = (record["goals"] as? String).flatMap { try? JSONDecoder().decode([SharedChallenge.Goal].self, from: Data($0.utf8)) } ?? []
        return SharedChallenge(id: record.recordID.recordName, title: title, startDate: start, days: days, goals: goals,
                               leaderID: leader, leaderName: record["leaderName"] as? String ?? "",
                               isPublic: (record["isPublic"] as? Int ?? 1) != 0, created: record.creationDate)
    }

    /// Today's board: the leader, plus everyone who has logged on it today.
    static func standings(_ challenge: SharedChallenge, day: Int, crewKey: String) async -> [Standing] {
        var board: [String: Standing] = [challenge.leaderID: Standing(id: challenge.leaderID, name: challenge.leaderName)]
        // REM: amber 215: everyone who joined is on the board, at 0 until they log.
        for (id, name) in await members(crewID: challenge.id, crewKey: crewKey) { board[id] = Standing(id: id, name: name) }
        let query = CKQuery(recordType: LegendTypes.progress, predicate: NSPredicate(format: "crewID == %@ AND dayNumber == %d", challenge.id, day))
        if let (results, _) = try? await space.records(matching: query, resultsLimit: 400) {
            for record in results.compactMap({ try? $0.1.get() }) {
                guard let member = record["memberID"] as? String, creator(of: record, crewKey: crewKey) == member else { continue }
                var row = board[member] ?? Standing(id: member, name: "")
                if let name = record["name"] as? String, !name.isEmpty { row.name = name }
                row.reps = record["reps"] as? Int ?? 0
                row.complete = (record["complete"] as? Int ?? 0) == 1
                row.minutes = record["minutes"] as? Int ?? 0
                row.calories = record["calories"] as? Int ?? 0
                board[member] = row
            }
        }
        // REM: amber 267, his Rep Crew word: "if a crew member is banned their name is replaced on leaderboards as
        // REM: 'Disqualified'".
        for id in await banned(crewID: challenge.id, leaderID: challenge.leaderID, crewKey: crewKey) where board[id] != nil {
            board[id]?.name = "Disqualified"
            board[id]?.disqualified = true
        }
        // REM: 0.7: a hidden person's board row doesn't show (the leader's own row stays, so the board still has an owner).
        let hidden = await MainActor.run { hiddenKeys }
        for id in hidden where id != challenge.leaderID { board[id] = nil }
        return board.values
            .sorted { $0.reps != $1.reps ? $0.reps > $1.reps : $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
