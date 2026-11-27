//
//  AskToJoin.swift
//  Legend
//
//  Ask to Join: on someone else's public challenge you ask its leader; the leader gets a notification and answers
//  Approve or Decline on the challenge's page; you get a notification with the answer, and once approved you join it
//  (it becomes one of your challenges, and your reps go on its board).
//
//  REM: amber 215 (checklist #5, Rep Crew 798dbd3). Settled 2026-11-08: Rep Crew's features merge into Legend. His Rep
//  REM: Crew word, 2026-10-22: the crew can "click a button to request the crew leader of the challenge the crew member is
//  REM: looking at to request to tap in and join" — "it would cause viral participation".
//  REM: Rep Crew's iCloud container (his word 2026-11-08 21:1x/21:2x: "keep using the rep crew icloud container because
//  REM: everything will eventually go back to rep crew"). Rep Crew's own record types, already in Production:
//    JoinRequest   name = join.<crewID>.<requesterID>   crewID, leaderID, requesterID, name, crewNumber, title, requestedAt
//    CrewChallenge memberIDs / declinedIDs              only the leader can change it, so the answer lives there
//    Membership    name = <crewID>.<memberID>           written by whoever joins, so the board lists them
//    CrewMessage   kind "welcome", toID = requester     the answer, which notifies them
//
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import CloudKit
import SwiftData
import SwiftUI

struct JoinRequest: Identifiable {
    let id: String
    let crewID: String
    let requesterID: String
    let name: String
}

/// Where you stand on someone else's challenge.
enum JoinStanding { case loading, canAsk, asked, approved, declined, banned }

extension SharedChallenges {
    /// Sends the leader your request. Asking twice replaces the first one.
    static func askToJoin(_ challenge: SharedChallenge, crewKey: String, handle: String) async -> Bool {
        let record = CKRecord(recordType: LegendTypes.joinRequest, recordID: CKRecord.ID(recordName: "join.\(challenge.id).\(crewKey)"))
        record["crewID"] = challenge.id
        record["leaderID"] = challenge.leaderID
        record["requesterID"] = crewKey
        record["name"] = handle
        record["crewNumber"] = 0
        record["title"] = challenge.title
        record["requestedAt"] = Date.now
        return (try? await space.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)) != nil
    }

    static func joinStanding(_ challenge: SharedChallenge, crewKey: String) async -> JoinStanding {
        // REM: amber 267: someone the leader banned can't rejoin.
        if await banned(crewID: challenge.id, leaderID: challenge.leaderID, crewKey: crewKey).contains(crewKey) { return .banned }
        if let record = try? await space.record(for: CKRecord.ID(recordName: challenge.id)) {
            if (record["memberIDs"] as? [String] ?? []).contains(crewKey) { return .approved }
            if (record["declinedIDs"] as? [String] ?? []).contains(crewKey) { return .declined }
        }
        if (try? await space.record(for: CKRecord.ID(recordName: "join.\(challenge.id).\(crewKey)"))) != nil { return .asked }
        return .canAsk
    }

    /// Leader: requests on your challenge not answered yet. A request counts only if its requester made it.
    static func joinRequests(crewID: String, crewKey: String) async -> [JoinRequest] {
        let query = CKQuery(recordType: LegendTypes.joinRequest, predicate: NSPredicate(format: "crewID == %@", crewID))
        guard let (results, _) = try? await space.records(matching: query) else { return [] }
        var answered: Set<String> = []
        if let record = try? await space.record(for: CKRecord.ID(recordName: crewID)) {
            answered.formUnion(record["memberIDs"] as? [String] ?? [])
            answered.formUnion(record["declinedIDs"] as? [String] ?? [])
        }
        return results.compactMap { try? $0.1.get() }.compactMap { record -> JoinRequest? in
            guard let id = record["requesterID"] as? String, creator(of: record, crewKey: crewKey) == id,
                  !answered.contains(id) else { return nil }
            return JoinRequest(id: record.recordID.recordName, crewID: crewID, requesterID: id,
                               name: record["name"] as? String ?? "")
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Leader: Approve adds them to the challenge, Decline records it; either way they get a notification.
    static func answer(_ request: JoinRequest, approve: Bool, title: String, crewKey: String, handle: String) async -> Bool {
        do {
            let record = try await space.record(for: CKRecord.ID(recordName: request.crewID))
            let key = approve ? "memberIDs" : "declinedIDs"
            var ids = record[key] as? [String] ?? []
            if !ids.contains(request.requesterID) { ids.append(request.requesterID) }
            record[key] = ids
            _ = try await space.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
        } catch {
            return false
        }
        let note = CKRecord(recordType: LegendTypes.crewMessage)
        note["crewID"] = request.crewID
        note["text"] = approve ? "You're in \(title). Open Rep Crew Accountability → Challenges to join it." : "Your request to join \(title) was declined."
        note["senderID"] = crewKey
        note["senderName"] = handle
        note["kind"] = "welcome"
        note["toID"] = request.requesterID
        note["sentAt"] = Date.now
        note["title"] = approve ? "✅ \(handle)" : handle
        _ = try? await space.modifyRecords(saving: [note], deleting: [], savePolicy: .allKeys)
        return true
    }

    /// You join an approved challenge: it becomes one of yours (its goals, its days), and the board lists you.
    @MainActor static func join(_ challenge: SharedChallenge, crewKey: String, handle: String, context: ModelContext) async {
        let mine = Challenge(title: challenge.title, startDate: challenge.startDate, days: challenge.days)
        mine.crewID = challenge.id
        mine.leaderID = challenge.leaderID
        mine.isPublic = challenge.isPublic
        context.insert(mine)
        for (order, goal) in challenge.goals.enumerated() {
            let g = ExerciseGoal(name: goal.name, dailyTarget: goal.target, order: order)
            g.unitName = ExerciseUnit(stored: goal.unit).rawValue
            g.challenge = mine
            context.insert(g)
        }
        try? context.save()
        let record = CKRecord(recordType: LegendTypes.membership, recordID: CKRecord.ID(recordName: "\(challenge.id).\(crewKey)"))
        record["crewID"] = challenge.id
        record["leaderID"] = challenge.leaderID
        record["memberID"] = crewKey
        record["name"] = handle
        record["crewNumber"] = 0
        _ = try? await space.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    /// Everyone who joined a challenge, by key → handle (for its board).
    static func members(crewID: String, crewKey: String) async -> [String: String] {
        let query = CKQuery(recordType: LegendTypes.membership, predicate: NSPredicate(format: "crewID == %@", crewID))
        guard let (results, _) = try? await space.records(matching: query) else { return [:] }
        var out: [String: String] = [:]
        for record in results.compactMap({ try? $0.1.get() }) {
            guard let id = record["memberID"] as? String, creator(of: record, crewKey: crewKey) == id else { continue }
            out[id] = record["name"] as? String ?? ""
        }
        return out
    }

    /// Notifications both ways: the leader hears of each request; the requester hears the answer.
    /// REM: Legend's own subscription IDs, so Rep Crew's subscriptions in the same container are left alone.
    static func subscribeToJoins(crewKey: String) async {
        #if !os(tvOS)
        let asked = CKQuerySubscription(recordType: LegendTypes.joinRequest, predicate: NSPredicate(format: "leaderID == %@", crewKey),
                                        subscriptionID: "legend-join-requests", options: [.firesOnRecordCreation])
        let askedInfo = CKSubscription.NotificationInfo()
        askedInfo.titleLocalizationKey = "%1$@ asked to join"
        askedInfo.titleLocalizationArgs = ["name"]
        askedInfo.alertLocalizationKey = "%1$@"
        askedInfo.alertLocalizationArgs = ["title"]
        askedInfo.soundName = "default"
        asked.notificationInfo = askedInfo
        let answered = CKQuerySubscription(recordType: LegendTypes.crewMessage,
                                           predicate: NSPredicate(format: "toID == %@ AND kind == %@", crewKey, "welcome"),
                                           subscriptionID: "legend-join-answers", options: [.firesOnRecordCreation])
        let answeredInfo = CKSubscription.NotificationInfo()
        answeredInfo.titleLocalizationKey = "%1$@"
        answeredInfo.titleLocalizationArgs = ["title"]
        answeredInfo.alertLocalizationKey = "%1$@"
        answeredInfo.alertLocalizationArgs = ["text"]
        answeredInfo.soundName = "default"
        answered.notificationInfo = answeredInfo
        // REM: amber 277: each is its own switch in Settings → Notifications (NotificationChoices.swift).
        let on = [asked, answered].filter { LegendAlerts.isOn($0.subscriptionID) }
        let off = [asked, answered].map(\.subscriptionID).filter { !LegendAlerts.isOn($0) }
        _ = try? await space.modifySubscriptions(saving: on, deleting: off)
        #endif
    }
}

// MARK: - On someone else's challenge

struct AskToJoinSection: View {
    let challenge: SharedChallenge
    @EnvironmentObject private var session: Session
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var standing = JoinStanding.loading
    @State private var working = false

    var body: some View {
        Section {
            switch standing {
            case .loading:
                ProgressView()
            case .canAsk:
                button("Ask to Join", icon: "hand.raised.fill") {
                    guard let key = await SharedChallenges.crewKey() else { return }
                    if await SharedChallenges.askToJoin(challenge, crewKey: key, handle: session.me?.handle ?? "") { standing = .asked }
                }
            case .asked:
                Text("You asked to join. You'll get a notification when \(leader) answers.").font(AppFont.body)
            case .approved:
                button("Join This Challenge", icon: "checkmark.circle.fill") {
                    guard let key = await SharedChallenges.crewKey() else { return }
                    await SharedChallenges.join(challenge, crewKey: key, handle: session.me?.handle ?? "", context: context)
                    dismiss()
                }
            case .declined:
                Text("\(leader) declined your request to join.").font(AppFont.body)
            case .banned:
                Text("\(leader) removed you from this challenge.").font(AppFont.body)
            }
        }
        .task {
            guard let key = await SharedChallenges.crewKey() else { standing = .canAsk; return }
            standing = await SharedChallenges.joinStanding(challenge, crewKey: key)
        }
    }

    private var leader: String { challenge.leaderName.isEmpty ? "the leader" : challenge.leaderName }

    private func button(_ title: String, icon: String, action: @escaping () async -> Void) -> some View {
        Button {
            working = true
            Task { await action(); working = false }
        } label: {
            Label(title, systemImage: icon).font(AppFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .tint(ButtonBlue.filled)
        .listRowBackground(Color.clear)
        .disabled(working)
    }
}

// MARK: - On your own challenge (leader)

struct JoinRequestsSection: View {
    let challenge: Challenge
    @EnvironmentObject private var session: Session
    @State private var requests: [JoinRequest] = []

    var body: some View {
        Group {
            if !requests.isEmpty {
                Section {
                    ForEach(requests) { request in
                        VStack(alignment: .leading, spacing: 10) {
                            Text("\(request.name.isEmpty ? "A member" : request.name) asked to join").font(AppFont.bodyBold)
                            HStack(spacing: 12) {
                                Button("Approve") { answer(request, true) }
                                    .buttonStyle(.borderedProminent).tint(ButtonBlue.filled)
                                Button("Decline") { answer(request, false) }
                                    .buttonStyle(.bordered).tint(ButtonBlue.text)
                            }
                            .font(AppFont.bodyBold)
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("Join Requests").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard !challenge.crewID.isEmpty, let key = await SharedChallenges.crewKey(), challenge.leaderID == key else { return }
        requests = await SharedChallenges.joinRequests(crewID: challenge.crewID, crewKey: key)
    }

    private func answer(_ request: JoinRequest, _ approve: Bool) {
        Task {
            guard let key = await SharedChallenges.crewKey() else { return }
            if await SharedChallenges.answer(request, approve: approve, title: challenge.title, crewKey: key,
                                             handle: session.me?.handle ?? "") {
                requests.removeAll { $0.id == request.id }
            }
        }
    }
}
