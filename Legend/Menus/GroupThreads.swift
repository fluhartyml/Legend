//
//  GroupThreads.swift
//  Legend
//
//  Merge blueprint Phase 4 (amber C-008): two groups share one thread.
//  REM: Michael 2026-11-26: "we talked something like conferences as a metaphor we were trying to use metephors as related
//  REM: to bbs s to only describe what we mean". So this is a plain thread between two groups, not BBS echo conferences.
//  REM: 4.1: a group's leader invites another group's leader; that leader accepts or declines (the shape of Rep Crew's
//  REM: group invite, Rep Crew/Groups.swift:207-235). 4.2: after acceptance both groups see one thread, made of crew
//  REM: messages whose crewID is the pair's thread ID, shown with the same list and reply code as Message Crew
//  REM: (CrewMessagesSection). No new record type, so no schema deploy.
//  REM: Michael 2026-11-27: Rep Crew is read-only. Everything here is a LegendTypes.crewMessage record (Legend-only name),
//  REM: so nothing lands on Smitty's phones while we test.
//  REM: Records, all on board "groupthreads":
//    gtinvite.<from group>+<to group>  kind groupThreadInvite, written by the inviting group's leader, toID = other leader
//    gtanswer.<from group>+<to group>  kind groupThreadAccept / groupThreadDecline, written by the invited group's leader
//  REM: Each counts only when its writer (CloudKit's creator) is that group's leader, the rule Rep Crew uses for invites.
//  REM: An answer counts only if it is newer than the invite, so a leader can invite again after a Decline.
//  REM: SECURITY-AUDIT C1/H2 (blueprint risk 6): public records are world-readable; the thread is hidden on screen from
//  REM: anyone outside the two groups, but the data itself is not secret. Don't put anything private in it.
//

import CloudKit
import SwiftUI

@MainActor
final class GroupThreads: ObservableObject {
    static let shared = GroupThreads()

    static let board = "groupthreads"
    enum Kind {
        static let invite = "groupThreadInvite"
        static let accept = "groupThreadAccept"
        static let decline = "groupThreadDecline"
    }

    struct Link: Identifiable, Equatable {
        enum State { case waiting, accepted, declined }
        /// The inviting group and the invited group (Rep Crew group IDs, group.<UUID>).
        let from: String
        let to: String
        var state: State
        let sentAt: Date
        var id: String { "\(from)+\(to)" }
        var threadID: String { GroupThreads.threadID(from, to) }
        func other(than groupID: String) -> String { from == groupID ? to : from }
    }

    @Published private(set) var links: [Link] = []
    @Published private(set) var loaded = false

    private var db: CKDatabase { SharedChallenges.space }
    private var groups: RepCrewGroups { RepCrewGroups.shared }

    /// One thread per pair of groups, whichever invited.
    nonisolated static func threadID(_ a: String, _ b: String) -> String { "groupthread." + [a, b].sorted().joined(separator: "+") }

    func leader(_ groupID: String) -> String? { groups.conferences.first { $0.repCrewGroupID == groupID }?.leaderID }
    func name(_ groupID: String) -> String { groups.conferences.first { $0.repCrewGroupID == groupID }?.name ?? "Another group" }

    private static func pair(_ recordName: String, prefix: String) -> (from: String, to: String)? {
        guard recordName.hasPrefix(prefix) else { return nil }
        let parts = recordName.dropFirst(prefix.count).split(separator: "+").map(String.init)
        guard parts.count == 2, parts[0] != parts[1] else { return nil }
        return (parts[0], parts[1])
    }

    func load() async {
        guard let key = await SharedChallenges.crewKey() else { return }
        if groups.conferences.isEmpty { await groups.refresh() }
        let query = CKQuery(recordType: LegendTypes.crewMessage, predicate: NSPredicate(format: "crewID == %@", Self.board))
        guard let (results, _) = try? await db.records(matching: query, resultsLimit: 400) else { return }
        var invites: [String: Link] = [:]
        var answers: [String: (accepted: Bool, at: Date)] = [:]
        for record in results.compactMap({ try? $0.1.get() }) {
            let name = record.recordID.recordName
            let kind = record["kind"] as? String
            let at = record["sentAt"] as? Date ?? record.creationDate ?? .distantPast
            let by = SharedChallenges.creator(of: record, crewKey: key)
            if kind == Kind.invite, let pair = Self.pair(name, prefix: "gtinvite."),
               let by, by == leader(pair.from), leader(pair.to) != nil {
                invites["\(pair.from)+\(pair.to)"] = Link(from: pair.from, to: pair.to, state: .waiting, sentAt: at)
            } else if kind == Kind.accept || kind == Kind.decline, let pair = Self.pair(name, prefix: "gtanswer."),
                      let by, by == leader(pair.to) {
                answers["\(pair.from)+\(pair.to)"] = (kind == Kind.accept, at)
            }
        }
        links = invites.values.map { invite in
            var link = invite
            if let answer = answers[invite.id], answer.at >= invite.sentAt { link.state = answer.accepted ? .accepted : .declined }
            return link
        }
        .sorted { $0.sentAt > $1.sentAt }
        loaded = true
    }

    /// 4.1. Leader of `from` only: invites the group `to`. Inviting again replaces the earlier invite.
    func invite(from: String, to: String, senderName: String) async throws {
        guard let key = await SharedChallenges.crewKey(), from != to, leader(from) == key, let toLeader = leader(to) else { return }
        let id = CKRecord.ID(recordName: "gtinvite.\(from)+\(to)")
        let record = (try? await db.record(for: id)) ?? CKRecord(recordType: LegendTypes.crewMessage, recordID: id)
        record["crewID"] = Self.board
        record["kind"] = Kind.invite
        record["senderID"] = key
        record["senderName"] = senderName
        record["toID"] = toLeader
        record["sentAt"] = Date.now
        record["title"] = "👥 \(senderName) invited your group"
        record["text"] = "\(name(from)) invited \(name(to)) to share a thread. Open your group's page to accept or decline."
        _ = try await db.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        await load()
    }

    /// 4.1. Leader of the invited group only: Accept or Decline.
    func answer(_ link: Link, accept: Bool, senderName: String) async throws {
        guard let key = await SharedChallenges.crewKey(), leader(link.to) == key, let fromLeader = leader(link.from) else { return }
        let id = CKRecord.ID(recordName: "gtanswer.\(link.from)+\(link.to)")
        let record = (try? await db.record(for: id)) ?? CKRecord(recordType: LegendTypes.crewMessage, recordID: id)
        record["crewID"] = Self.board
        record["kind"] = accept ? Kind.accept : Kind.decline
        record["senderID"] = key
        record["senderName"] = senderName
        record["toID"] = fromLeader
        record["sentAt"] = Date.now
        record["title"] = accept ? "👥 \(senderName) accepted" : "👥 \(senderName) declined"
        record["text"] = accept ? "\(name(link.to)) accepted. Your groups now share a thread."
                                : "\(name(link.to)) declined the shared thread."
        _ = try await db.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        await load()
    }

    /// A leader hears about invites and answers sent to them. Safe to run every time.
    nonisolated static func subscribe(crewKey: String) async {
        #if !os(tvOS)
        let subscription = CKQuerySubscription(recordType: LegendTypes.crewMessage,
                                               predicate: NSPredicate(format: "crewID == %@ AND toID == %@", board, crewKey),
                                               subscriptionID: "legend-group-threads", options: [.firesOnRecordCreation, .firesOnRecordUpdate])
        let info = CKSubscription.NotificationInfo()
        info.titleLocalizationKey = "%1$@"
        info.titleLocalizationArgs = ["title"]
        info.alertLocalizationKey = "%1$@"
        info.alertLocalizationArgs = ["text"]
        info.soundName = "default"
        subscription.notificationInfo = info
        _ = try? await SharedChallenges.space.modifySubscriptions(saving: [subscription], deleting: [])
        #endif
    }
}

// MARK: - On a group's page

/// Shared threads with other groups: open ones for every member; invites, answers and Invite for the leader.
struct GroupThreadsSection: View {
    let conference: Conference
    let groupID: String
    @EnvironmentObject private var session: Session
    @ObservedObject private var threads = GroupThreads.shared
    @ObservedObject private var groups = RepCrewGroups.shared
    @State private var working = false
    @State private var problem: String?

    private var isLeader: Bool { groups.myCrewID != nil && groups.myCrewID == conference.leaderID }
    private var canSee: Bool { isLeader || groups.mine.contains(groupID) }
    private var ours: [GroupThreads.Link] { threads.links.filter { $0.from == groupID || $0.to == groupID } }
    /// One row per other group, even if both leaders invited each other.
    private var open: [GroupThreads.Link] {
        var seen: Set<String> = []
        return ours.filter { $0.state == .accepted && seen.insert($0.threadID).inserted }
    }
    private var openIDs: Set<String> { Set(open.map(\.threadID)) }
    private var incoming: [GroupThreads.Link] { ours.filter { $0.to == groupID && $0.state == .waiting && !openIDs.contains($0.threadID) } }
    private var outgoing: [GroupThreads.Link] { ours.filter { $0.from == groupID && $0.state != .accepted && !openIDs.contains($0.threadID) } }
    private var myName: String { session.me?.handle ?? "A leader" }

    var body: some View {
        if canSee {
            Section {
                if !threads.loaded {
                    ProgressView()
                } else if open.isEmpty && (!isLeader || (incoming.isEmpty && outgoing.isEmpty)) {
                    EmptyLine(isLeader ? "No shared threads yet. Invite another group to start one." : "No shared threads yet.",
                              icon: "bubble.left.and.bubble.right")
                }
                ForEach(open) { link in
                    NavigationLink {
                        GroupThreadScreen(conference: conference, groupID: groupID, otherID: link.other(than: groupID), threadID: link.threadID)
                    } label: {
                        Label("With \(threads.name(link.other(than: groupID)))", systemImage: "bubble.left.and.bubble.right.fill")
                            .font(AppFont.bodyBold)
                    }
                }
                if isLeader {
                    ForEach(incoming) { link in
                        VStack(alignment: .leading, spacing: 8) {
                            Text("\(threads.name(link.from)) invited your group to share a thread").font(AppFont.bodyBold)
                            HStack(spacing: 20) {
                                Button("Accept") { Task { await answer(link, accept: true) } }.font(AppFont.bodyBold)
                                    .accessibilityIdentifier("acceptGroupThread")
                                Button("Decline") { Task { await answer(link, accept: false) } }.font(AppFont.bodyBold)
                            }
                            .buttonStyle(.borderless)
                            .disabled(working)
                        }
                        .padding(.vertical, 4)
                    }
                    ForEach(outgoing) { link in
                        HStack {
                            Text(threads.name(link.to)).font(AppFont.bodyBold)
                            Spacer()
                            Text(link.state == .declined ? "Declined" : "Invited, waiting").font(AppFont.body).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    NavigationLink { InviteGroupScreen(conference: conference, groupID: groupID) } label: {
                        Label("Invite Another Group", systemImage: "person.3.sequence.fill").font(AppFont.bodyBold)
                    }
                    .accessibilityIdentifier("inviteAnotherGroup")
                }
                if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            } header: {
                Text("Shared Threads").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            }
            .task { await threads.load() }
        }
    }

    private func answer(_ link: GroupThreads.Link, accept: Bool) async {
        working = true
        do { try await threads.answer(link, accept: accept, senderName: myName); problem = nil }
        catch { problem = "Couldn't send your answer: \(error.localizedDescription)" }
        working = false
    }
}

/// The leader picks another group to invite.
private struct InviteGroupScreen: View {
    let conference: Conference
    let groupID: String
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var threads = GroupThreads.shared
    @ObservedObject private var groups = RepCrewGroups.shared
    @State private var working = false
    @State private var problem: String?

    /// Every other group not already sharing a thread with this one or waiting on this one's invite.
    private var candidates: [Conference] {
        let busy = Set(threads.links.filter { link in
            (link.from == groupID || link.to == groupID) && (link.state == .accepted || (link.from == groupID && link.state == .waiting))
        }.map { $0.other(than: groupID) })
        return groups.conferences.filter { $0.repCrewGroupID != nil && $0.repCrewGroupID != groupID && !busy.contains($0.repCrewGroupID!) }
    }

    var body: some View {
        MenuFrame(page: "Invite a Group") {
            Section {
                if candidates.isEmpty { EmptyLine("No other groups to invite.", icon: "person.3") }
                ForEach(candidates) { other in
                    Button { Task { await invite(other) } } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(other.name).font(AppFont.bodyBold)
                            Text("Leader: \(other.leaderName ?? "Crew leader")").font(AppFont.body).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    .disabled(working)
                }
                if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            } footer: {
                Text("Their leader gets your invite and can accept or decline. Once accepted, both groups share one thread.")
                    .font(AppFont.body)
            }
        }
        .tint(conference.themeChoice.color)
    }

    private func invite(_ other: Conference) async {
        guard let otherID = other.repCrewGroupID else { return }
        working = true
        do {
            try await threads.invite(from: groupID, to: otherID, senderName: session.me?.handle ?? "A leader")
            dismiss()
        } catch {
            problem = "Couldn't send the invite: \(error.localizedDescription)"
        }
        working = false
    }
}

/// 4.2: the shared thread itself.
private struct GroupThreadScreen: View {
    let conference: Conference
    let groupID: String
    let otherID: String
    let threadID: String
    @ObservedObject private var threads = GroupThreads.shared
    @ObservedObject private var groups = RepCrewGroups.shared

    var body: some View {
        MenuFrame(page: "With \(threads.name(otherID))") {
            if let key = groups.myCrewID {
                CrewMessagesSection(threadID: threadID, leaderID: conference.leaderID ?? "", crewKey: key,
                                    header: "\(conference.name) and \(threads.name(otherID))")
            } else {
                Section { ProgressView() }
            }
        }
        .tint(conference.themeChoice.color)
    }
}
