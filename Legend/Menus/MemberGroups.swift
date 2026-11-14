//
//  MemberGroups.swift
//  Legend
//
//  Member groups and joining (Legend 202): any verified member starts a group, it waits for a coach's approval, and
//  nobody is in any group until they tap Join.
//  REM: his words 2026-11-13: "they should not be automatically entered in the group without their asking to be in it
//  REM: first" · "its not based on 775 for everone because its has to be able to let someone from 90210 or 45230 to make a
//  REM: group in their zip code and it shouldnt be exclusive to only people in the same zip code" · "any member can start a
//  REM: group that is verified and has had aproval by a coach after they have made the group" · "they make it like they
//  REM: are allowed to but it goes into a queue to get any coach approval" · "it also tells the maker of the group it is
//  REM: pending coach approval so they dont think its broken and try to make fifty more new groups wondering why none
//  REM: show up". Locked 2026-11-06 as B-101.2–101.4: Pending until approved, visible only to its maker and the coaches;
//  REM: approve sends the invite letters, decline sends the maker the reason; an invite is never a membership; a rename
//  REM: of an approved group sends it back to Pending; a limit on pending groups. Records: Board "Member groups".
//  REM: NOT built yet (B-101.3 / 101.4): Pass the Baton, co-moderators, No Thanks blocking future invites, report and
//  REM: suspend a group, and a daily invite cap across groups.

import SwiftUI

/// Every member group, approval, decline and join on the board, read once and shared.
@MainActor
final class MemberGroups: ObservableObject {
    static let shared = MemberGroups()

    /// A member's group, with where it stands.
    struct Proposal: Identifiable {
        enum Status: Equatable { case pending, approved, declined(String) }
        let conference: Conference
        let moderator: String
        let handle: String
        let recordName: String
        let status: Status
        var id: UUID { conference.id }
    }

    /// Pending groups one member may have waiting at once (B-101.4: "a limit on pending groups").
    static let pendingLimit = 3
    /// People one group may invite (B-101.4: an invite cap).
    static let inviteLimit = 30

    @Published private(set) var mail: [Board.GroupMail] = []
    @Published private(set) var proposals: [Proposal] = []
    private var coaches: Set<String> = []

    func refresh(_ session: Session) async {
        guard let me = session.myKey, let system = session.system else { return }
        coaches = Set([system.sysop] + system.coSysops)
        guard let all = try? await Board.groupMail(myKey: me) else { return }
        mail = all
        proposals = Self.build(all, coaches: coaches)
        session.objectWillChange.send()
    }

    private static func lines(_ text: String) -> [String] { text.components(separatedBy: "\n") }

    private static func build(_ mail: [Board.GroupMail], coaches: Set<String>) -> [Proposal] {
        let decoder = JSONDecoder()
        let groupRecords: [Board.GroupMail] = mail.filter { $0.kind == "group" }
        let built: [Proposal] = groupRecords.compactMap { record -> Proposal? in
            guard var conference = try? decoder.decode(Conference.self, from: Data(record.text.utf8)) else { return nil }
            guard record.id == "group-" + conference.id.uuidString else { return nil }
            conference.rule = ""   // a member's group is open to anyone who asks; only the head coach's groups have rules
            let id = conference.id.uuidString
            let approvals = mail.filter { $0.kind == "groupok" && coaches.contains($0.fromKey) && lines($0.text).first == id }
            // REM: an approval counts only for the name and description it approved (B-101.4: no bait-and-switch).
            let approved = approvals.contains { lines($0.text).dropFirst().joined(separator: "\n") == conference.name + "\n" + conference.about }
            let declines = mail.filter { $0.kind == "groupno" && coaches.contains($0.fromKey) && lines($0.text).first == id }
                .filter { ($0.sent ?? .distantPast) > (record.changed ?? .distantPast) }   // edited after a decline: back in line
                .sorted { ($0.sent ?? .distantPast) > ($1.sent ?? .distantPast) }
            let status: Proposal.Status
            if approved { status = .approved }
            else if let no = declines.first { status = .declined(lines(no.text).dropFirst().joined(separator: "\n")) }
            else { status = .pending }
            return Proposal(conference: conference, moderator: record.fromKey, handle: record.handle, recordName: record.id, status: status)
        }
        return built.sorted { $0.conference.name.localizedCaseInsensitiveCompare($1.conference.name) == .orderedAscending }
    }

    var approved: [Conference] { proposals.filter { $0.status == .approved }.map(\.conference) }
    var waiting: [Proposal] { proposals.filter { $0.status == .pending } }
    func mine(_ key: String?) -> [Proposal] { proposals.filter { $0.moderator == key } }
    func moderator(of id: UUID) -> String? { proposals.first { $0.id == id }?.moderator }
    func proposal(_ id: UUID) -> Proposal? { proposals.first { $0.id == id } }

    /// Who tapped Join (or asked to join) on this group.
    func joiners(_ id: UUID) -> Set<String> {
        Set(mail.filter { ($0.kind == "joined" || $0.kind == "join") && $0.text == id.uuidString }.map(\.fromKey))
    }

    func hasJoined(_ id: UUID, _ key: String) -> Bool { joiners(id).contains(key) }

    /// Was this group approved before (so the invite letters already went out)?
    func wasApprovedBefore(_ id: UUID) -> Bool {
        mail.contains { $0.kind == "groupok" && coaches.contains($0.fromKey) && Self.lines($0.text).first == id.uuidString }
    }
}

extension Session {
    /// A coach: the head coach or a coach (co-sysop). Any of them may approve a member's group.
    var isCoach: Bool { isSysop || isCoSysop }

    /// The head coach's groups and the approved member groups.
    var allGroups: [Conference] { (system?.conferences ?? []) + MemberGroups.shared.approved }

    /// May you tap Join? Its rule lets you see it, or you were invited or let in.
    func canJoin(_ conference: Conference) -> Bool {
        if passes(conference.rule) { return true }
        guard let me = myKey else { return false }
        return (conference.invited ?? []).contains(me)
    }

    /// Start a member group, or save your edit of one. It waits for a coach either way.
    func saveMemberGroup(_ conference: Conference) async throws {
        let text = String(decoding: try JSONEncoder().encode(conference), as: UTF8.self)
        try await Board.saveGroupMail("group-\(conference.id.uuidString)", kind: "group", text: text, handle: me?.handle ?? "")
        log("%UN sent the group \(conference.name) for coach approval")
        await MemberGroups.shared.refresh(self)
    }

    func join(_ conference: Conference) async throws {
        guard let me = myKey else { return }
        try await Board.saveGroupMail("joined-\(conference.id.uuidString)-\(me)", kind: "joined", text: conference.id.uuidString,
                                      handle: self.me?.handle ?? "")
        log("%UN joined the group \(conference.name)")
        await MemberGroups.shared.refresh(self)
    }

    func leave(_ conference: Conference) async throws {
        guard let me = myKey else { return }
        for record in MemberGroups.shared.mail where (record.kind == "joined" || record.kind == "join")
            && record.fromKey == me && record.text == conference.id.uuidString {
            try await Board.deleteGroupMail(record.id)
        }
        log("%UN left the group \(conference.name)")
        await MemberGroups.shared.refresh(self)
    }
}

// MARK: - Join and Leave, on a group's page

struct JoinGroupSection: View {
    @EnvironmentObject private var session: Session
    let conference: Conference
    @State private var working = false
    @State private var note: String?

    private var isModerator: Bool { MemberGroups.shared.moderator(of: conference.id) == session.myKey }

    var body: some View {
        if session.isIn(conference) {
            if isModerator {
                Section {
                    NavigationLink { MemberGroupEditor(original: conference) } label: {
                        Label("Edit Group", systemImage: "pencil").font(AppFont.bodyBold)
                    }
                } footer: {
                    Text("You started this group. A new name or description waits for a coach again.").font(AppFont.body)
                }
            } else {
                Section {
                    Button(role: .destructive) { act { try await session.leave(conference) } } label: {
                        Label("Leave Group", systemImage: "rectangle.portrait.and.arrow.right").font(AppFont.bodyBold)
                    }
                    .disabled(working)
                    if let note { Text(note).font(AppFont.body).foregroundStyle(.red) }
                }
            }
        } else if session.canJoin(conference) {
            Section {
                Text("You're not in this one yet.").font(AppFont.body)
                Button { act { try await session.join(conference) } } label: {
                    Label("Join", systemImage: "person.badge.plus").font(AppFont.bodyBold)
                }
                .disabled(working)
                .accessibilityIdentifier("joinConference")
                if let note { Text(note).font(AppFont.body).foregroundStyle(.red) }
            }
        } else {
            AskToJoinConference(conference: conference)
        }
    }

    private func act(_ work: @escaping () async throws -> Void) {
        Task {
            working = true
            note = nil
            do { try await work() } catch { note = Board.explain(error) }
            working = false
        }
    }
}

// MARK: - Your groups waiting, on Groups

struct MyPendingGroupsSection: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var groups = MemberGroups.shared

    private var waiting: [MemberGroups.Proposal] { groups.mine(session.myKey).filter { $0.status != .approved } }

    var body: some View {
        if !waiting.isEmpty {
            Section {
                ForEach(waiting) { proposal in
                    NavigationLink { MemberGroupEditor(original: proposal.conference) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(proposal.conference.name).font(AppFont.bodyBold)
                            switch proposal.status {
                            case .declined(let reason):
                                Text(reason.isEmpty ? "Not approved." : "Not approved: \(reason)").font(AppFont.body).foregroundStyle(.red)
                            default:
                                Text("Pending coach approval").font(AppFont.body).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } header: {
                Text("Groups you started").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                Text("It shows up for everyone once a coach approves it.").font(AppFont.body)
            }
        }
    }
}

// MARK: - Start a Group (any verified member) and edit your own

struct MemberGroupEditor: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var groups = MemberGroups.shared
    /// Nil: a new group.
    var original: Conference?
    @State private var draft = Conference(name: "")
    @State private var loaded = false
    @State private var roster: BoardRoster?
    @State private var search = ""
    @State private var working = false
    @State private var note: String?

    private var isNew: Bool { original == nil }
    private var myPending: Int { groups.mine(session.myKey).filter { $0.status == .pending }.count }
    private var name: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var invited: [String] { draft.invited ?? [] }

    var body: some View {
        MenuFrame(page: isNew ? "Start a Group" : "Edit Group") {
            if !session.emailVerified && !session.isCoach {
                Section {
                    Text("Verify your email in Settings to start a group.").font(AppFont.body)
                }
            } else if isNew && myPending >= MemberGroups.pendingLimit {
                Section {
                    Text("You have \(MemberGroups.pendingLimit) groups waiting for a coach. Once one is approved, you can start another.")
                        .font(AppFont.body)
                }
            } else {
                Section {
                    TextField("Name", text: $draft.name).font(AppFont.body)
                    TextField("What it's about", text: $draft.about, axis: .vertical).font(AppFont.body).lineLimit(2...6)
                } header: {
                    Text("Group").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                } footer: {
                    Text("Anyone can ask to join, wherever they live.").font(AppFont.body)
                }
                inviteSection
                Section {
                    Button { Task { await send() } } label: {
                        Label(isNew ? "Send for Approval" : "Save and Send for Approval", systemImage: "paperplane.fill")
                            .font(AppFont.bodyBold)
                    }
                    .disabled(working || name.isEmpty)
                    .accessibilityIdentifier("sendGroupForApproval")
                    if let note { Text(note).font(AppFont.body).foregroundStyle(.red) }
                } footer: {
                    Text("A coach approves it first. Until then it says Pending coach approval, and only you and the coaches see it. Invites go out when it's approved.")
                        .font(AppFont.body)
                }
            }
        }
        .task {
            if !loaded { draft = original ?? Conference(name: ""); loaded = true }
            roster = try? await BoardRoster.load(session)
        }
    }

    private var candidates: [BoardRoster.Person] {
        guard let roster else { return [] }
        let words = search.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return [] }
        return roster.people.filter { $0.id != session.myKey && $0.caller.handle.localizedCaseInsensitiveContains(words) }
    }

    private func handle(_ key: String) -> String { roster?.people.first { $0.id == key }?.caller.handle ?? "A member" }

    @ViewBuilder private var inviteSection: some View {
        Section {
            ForEach(invited, id: \.self) { key in
                Button(role: .destructive) { draft.invited = invited.filter { $0 != key } } label: {
                    Label("Remove \(handle(key))", systemImage: "person.badge.minus").font(AppFont.body)
                }
            }
            TextField("Find a crew member", text: $search).font(AppFont.body).autocorrectionDisabled()
            ForEach(candidates.filter { !invited.contains($0.id) }.prefix(10)) { person in
                Button {
                    guard invited.count < MemberGroups.inviteLimit else { return }
                    draft.invited = invited + [person.id]
                    search = ""
                } label: {
                    Label("Invite \(person.caller.handle)", systemImage: "person.badge.plus").font(AppFont.body)
                }
            }
        } header: {
            Text("Invite (\(invited.count) of \(MemberGroups.inviteLimit))").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            Text("An invite is a letter, not a membership. Each person decides whether to join.").font(AppFont.body)
        }
    }

    private func send() async {
        working = true
        note = nil
        draft.name = name
        draft.rule = ""
        if isNew { draft.created = .now }
        do {
            try await session.saveMemberGroup(draft)
            dismiss()
        } catch {
            note = Board.explain(error)
        }
        working = false
    }
}

// MARK: - The coaches' queue

struct GroupApprovalQueue: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var groups = MemberGroups.shared
    @State private var reasons: [UUID: String] = [:]
    @State private var working = false
    @State private var note: String?

    var body: some View {
        MenuFrame(page: "Groups to Approve") {
            if !session.isCoach {
                Section { Text("Only coaches approve groups.").font(AppFont.body) }
            } else if groups.waiting.isEmpty {
                Section { EmptyLine("No groups are waiting.", icon: "checkmark.circle") }
            } else {
                ForEach(groups.waiting) { proposal in
                    Section {
                        Text(proposal.conference.name).font(AppFont.bodyBold)
                        if !proposal.conference.about.isEmpty { Text(proposal.conference.about).font(AppFont.body) }
                        Text("Started by \(proposal.handle.isEmpty ? "a member" : proposal.handle)").font(AppFont.body).foregroundStyle(.secondary)
                        Text("Invites: \((proposal.conference.invited ?? []).count)").font(AppFont.body).foregroundStyle(.secondary)
                        Button { Task { await approve(proposal) } } label: {
                            Label("Approve", systemImage: "checkmark").font(AppFont.bodyBold)
                        }
                        .disabled(working)
                        TextField("Reason, if you decline", text: Binding(get: { reasons[proposal.id] ?? "" },
                                                                          set: { reasons[proposal.id] = $0 }))
                            .font(AppFont.body)
                        Button(role: .destructive) { Task { await decline(proposal) } } label: {
                            Label("Decline", systemImage: "xmark").font(AppFont.bodyBold)
                        }
                        .disabled(working)
                    }
                }
            }
            if let note { Section { Text(note).font(AppFont.body).foregroundStyle(.red) } }
        }
        .task { await groups.refresh(session) }
    }

    private func approve(_ proposal: MemberGroups.Proposal) async {
        guard let me = session.myKey else { return }
        working = true
        note = nil
        let group = proposal.conference
        let firstTime = !groups.wasApprovedBefore(group.id)
        do {
            try await Board.saveGroupMail("groupok-\(group.id.uuidString)-\(UUID().uuidString)", kind: "groupok",
                                          text: [group.id.uuidString, group.name, group.about].joined(separator: "\n"),
                                          handle: session.me?.handle ?? "")
            let center = MessageCenter()
            _ = await center.send("Your group \(group.name) is approved. Everyone can find it under Groups now.", to: proposal.moderator, myKey: me)
            if firstTime {
                let from = proposal.handle.isEmpty ? "A crew member" : proposal.handle
                for key in group.invited ?? [] {
                    _ = await center.send("\(from) invited you to join \(group.name). Open Groups, then Find a Group, and tap Join if you'd like to.",
                                          to: key, myKey: me)
                }
            }
            session.log("%UN approved the group \(group.name)")
            await groups.refresh(session)
        } catch {
            note = Board.explain(error)
        }
        working = false
    }

    private func decline(_ proposal: MemberGroups.Proposal) async {
        guard let me = session.myKey else { return }
        working = true
        note = nil
        let group = proposal.conference
        let reason = (reasons[group.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await Board.saveGroupMail("groupno-\(group.id.uuidString)-\(UUID().uuidString)", kind: "groupno",
                                          text: group.id.uuidString + "\n" + reason, handle: session.me?.handle ?? "")
            _ = await MessageCenter().send("Your group \(group.name) wasn't approved." + (reason.isEmpty ? "" : " The reason: \(reason)"),
                                           to: proposal.moderator, myKey: me)
            session.log("%UN declined the group \(group.name)")
            await groups.refresh(session)
        } catch {
            note = Board.explain(error)
        }
        working = false
    }
}
