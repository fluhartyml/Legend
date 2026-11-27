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
//  REM: B-101.3 / 101.4 BUILT 2026-11-14 in Legend (his "yes build them in legend"), rest of this file + GroupModeration.swift:
//  REM: his word 2026-11-06, "if they make a group they moderate the group and can 'pass the baton' off or add
//  REM: co-moderators to help them". Pass the Baton waits until the new moderator accepts; co-moderators can edit the
//  REM: group too; No Thanks can block future invites; anyone can report a group; a coach can suspend one; a daily invite
//  REM: cap across your groups; every moderator change goes in the log. "The server enforces every rule": as with the
//  REM: rest of the board, every app works out the moderator, co-moderators and suspension from WHO really wrote each
//  REM: record (CloudKit's creator), never from what a record says about itself.

import SwiftUI

/// Every member group, approval, decline and join on the board, read once and shared.
@MainActor
final class MemberGroups: ObservableObject {
    static let shared = MemberGroups()

    /// A member's group, with where it stands.
    struct Proposal: Identifiable {
        enum Status: Equatable { case pending, approved, declined(String) }
        let conference: Conference
        /// Whoever moderates it now: the maker, until they pass the baton and it's accepted.
        let moderator: String
        let creator: String
        let coModerators: Set<String>
        /// The moderator offered the role to this member, who hasn't accepted yet.
        let offeredTo: String?
        let offerRecord: String?
        let handle: String
        let recordName: String
        let status: Status
        /// A coach suspended it: hidden from everyone but its moderators and the coaches.
        let suspended: Bool
        var id: UUID { conference.id }
        func canEdit(_ key: String?) -> Bool { key != nil && (key == moderator || coModerators.contains(key!)) }
    }

    /// Pending groups one member may have waiting at once (B-101.4: "a limit on pending groups").
    static let pendingLimit = 3
    /// People one group may invite (B-101.4: an invite cap).
    static let inviteLimit = 30
    /// People one member may invite in a day, across all their groups (B-101.4: "a daily invite cap"). Claude's pick.
    static let dailyInviteLimit = 30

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

    static func lines(_ text: String) -> [String] { text.components(separatedBy: "\n") }
    private static func field(_ text: String, _ n: Int) -> String? { let l = lines(text); return l.count > n ? l[n] : nil }
    private static func bySent(_ a: Board.GroupMail, _ b: Board.GroupMail) -> Bool { (a.sent ?? .distantPast) < (b.sent ?? .distantPast) }

    private static func build(_ mail: [Board.GroupMail], coaches: Set<String>) -> [Proposal] {
        let decoder = JSONDecoder()
        // A group's own record is "group-<id>" (its maker's); a later moderator or co-moderator saves "group-<id>-<their key>".
        var copies: [UUID: [(record: Board.GroupMail, conference: Conference)]] = [:]
        for record in mail where record.kind == "group" {
            guard let conference = try? decoder.decode(Conference.self, from: Data(record.text.utf8)) else { continue }
            let base = "group-" + conference.id.uuidString
            guard record.id == base || record.id == base + "-" + record.fromKey else { continue }
            copies[conference.id, default: []].append((record, conference))
        }
        let built: [Proposal] = copies.compactMap { id, records -> Proposal? in
            let gid = id.uuidString
            guard let original = records.first(where: { $0.record.id == "group-" + gid }) else { return nil }
            let mine = mail.filter { field($0.text, 0) == gid }
            let creator = original.record.fromKey

            // Who moderates it: the maker, then each accepted baton in order. An offer counts only if the moderator of
            // that moment made it and it was their latest; the accept must come from the member it named.
            let offers = mine.filter { $0.kind == "baton" }.sorted(by: bySent)
            var moderator = creator
            var since = Date.distantPast
            var timeline: [(key: String, since: Date)] = [(creator, .distantPast)]
            var acceptHandle = original.record.handle
            for accept in mine.filter({ $0.kind == "batonok" }).sorted(by: bySent) {
                let at = accept.sent ?? .distantPast
                let latest = offers.last { $0.fromKey == moderator && ($0.sent ?? .distantPast) >= since && ($0.sent ?? .distantPast) <= at }
                guard let offer = latest, offer.id == field(accept.text, 1), field(offer.text, 1) == accept.fromKey else { continue }
                moderator = accept.fromKey
                since = at
                timeline.append((moderator, at))
                acceptHandle = accept.handle
            }
            func moderatorAt(_ date: Date?) -> String {
                let d = date ?? .distantPast
                return timeline.last { $0.since <= d }?.key ?? creator
            }
            let pending = offers.last { $0.fromKey == moderator && ($0.sent ?? .distantPast) >= since }
            let offeredTo = pending.flatMap { field($0.text, 1) }.flatMap { $0.isEmpty || $0 == moderator ? nil : $0 }

            // Co-moderators: added or removed only by whoever moderated it at the time.
            var coModerators: Set<String> = []
            for record in mine.filter({ $0.kind == "comod" }).sorted(by: bySent) where record.fromKey == moderatorAt(record.sent) {
                guard let key = field(record.text, 1), let state = field(record.text, 2) else { continue }
                if state == "on" { coModerators.insert(key) } else { coModerators.remove(key) }
            }
            coModerators.remove(moderator)

            // What it says: the newest copy saved by its moderator or a co-moderator; the maker's own if there's none.
            let editors = coModerators.union([moderator])
            let chosen = records.filter { editors.contains($0.record.fromKey) }
                .max { ($0.record.changed ?? .distantPast) < ($1.record.changed ?? .distantPast) } ?? original
            var conference = chosen.conference
            conference.rule = ""   // a member's group is open to anyone who asks; only the head coach's groups have rules

            let approvals = mine.filter { $0.kind == "groupok" && coaches.contains($0.fromKey) }
            // REM: an approval counts only for the name and description it approved (B-101.4: no bait-and-switch).
            let approved = approvals.contains { lines($0.text).dropFirst().joined(separator: "\n") == conference.name + "\n" + conference.about }
            let declines = mine.filter { $0.kind == "groupno" && coaches.contains($0.fromKey) }
                .filter { ($0.sent ?? .distantPast) > (chosen.record.changed ?? .distantPast) }   // edited after a decline: back in line
                .sorted { ($0.sent ?? .distantPast) > ($1.sent ?? .distantPast) }
            let status: Proposal.Status
            if approved { status = .approved }
            else if let no = declines.first { status = .declined(lines(no.text).dropFirst().joined(separator: "\n")) }
            else { status = .pending }
            let suspension = mine.filter { $0.kind == "groupsuspend" && coaches.contains($0.fromKey) }.max(by: bySent)
            return Proposal(conference: conference, moderator: moderator, creator: creator, coModerators: coModerators,
                            offeredTo: offeredTo, offerRecord: offeredTo == nil ? nil : pending?.id,
                            handle: acceptHandle, recordName: chosen.record.id, status: status,
                            suspended: suspension.map { field($0.text, 1) == "on" } ?? false)
        }
        return built.sorted { $0.conference.name.localizedCaseInsensitiveCompare($1.conference.name) == .orderedAscending }
    }

    /// Live for everyone: approved and not suspended.
    var approved: [Conference] { proposals.filter { $0.status == .approved && !$0.suspended }.map(\.conference) }
    var suspended: [Proposal] { proposals.filter(\.suspended) }
    var waiting: [Proposal] { proposals.filter { $0.status == .pending } }
    func mine(_ key: String?) -> [Proposal] { proposals.filter { $0.moderator == key } }
    func moderator(of id: UUID) -> String? { proposals.first { $0.id == id }?.moderator }
    func proposal(_ id: UUID) -> Proposal? { proposals.first { $0.id == id } }

    /// Who tapped Join (or asked to join) on this group.
    func joiners(_ id: UUID) -> Set<String> {
        Set(mail.filter { ($0.kind == "joined" || $0.kind == "join") && $0.text == id.uuidString }.map(\.fromKey))
    }

    func hasJoined(_ id: UUID, _ key: String) -> Bool { joiners(id).contains(key) }

    /// Members who said No Thanks and asked for no more invites from this group (B-101.4). Only their own record counts.
    func blocked(_ id: UUID) -> Set<String> {
        Set(mail.filter { $0.kind == "nothanks" && $0.id == "nothanks-\(id.uuidString)-\($0.fromKey)" && Self.field($0.text, 0) == id.uuidString
            && Self.field($0.text, 1) == "block" }.map(\.fromKey))
    }

    /// Did you say No Thanks to this group's invite?
    func saidNoThanks(_ id: UUID, _ key: String) -> Bool {
        mail.contains { $0.kind == "nothanks" && $0.fromKey == key && Self.field($0.text, 0) == id.uuidString }
    }

    /// Reports on live groups, newest first, for the coaches (B-101.4: anyone can report a group).
    var reports: [(proposal: Proposal, report: Board.GroupMail)] {
        mail.filter { $0.kind == "groupreport" }.sorted { !Self.bySent($0, $1) }.compactMap { report in
            guard let id = Self.field(report.text, 0).flatMap(UUID.init(uuidString:)), let proposal = proposal(id), !proposal.suspended
            else { return nil }
            // A coach already acted (suspended, then restored): only reports sent since then still need a look.
            let lastAction = mail.filter { $0.kind == "groupsuspend" && coaches.contains($0.fromKey) && Self.field($0.text, 0) == id.uuidString }
                .compactMap(\.sent).max() ?? .distantPast
            guard (report.changed ?? report.sent ?? .distantPast) > lastAction else { return nil }
            return (proposal, report)
        }
    }

    /// The reason in a report.
    static func reason(_ report: Board.GroupMail) -> String { lines(report.text).dropFirst().joined(separator: "\n") }

    /// People you invited today across every group you edit (B-101.4: the daily cap).
    func invitedToday(by key: String?) -> Int {
        guard let key else { return 0 }
        let today = Calendar.current.startOfDay(for: .now)
        let mine = mail.filter { $0.kind == "group" && $0.fromKey == key }
            .compactMap { try? JSONDecoder().decode(Conference.self, from: Data($0.text.utf8)) }
        return mine.reduce(0) { $0 + ($1.invitedOn ?? [:]).values.filter { $0 >= today }.count }
    }

    /// Was this group approved before (so the invite letters already went out)?
    func wasApprovedBefore(_ id: UUID) -> Bool {
        mail.contains { $0.kind == "groupok" && coaches.contains($0.fromKey) && Self.lines($0.text).first == id.uuidString }
    }
}

extension Session {
    /// A coach: the head coach or a coach (co-sysop). Any of them may approve a member's group.
    var isCoach: Bool { isSysop || isCoSysop }

    /// The head coach's groups and the approved member groups.
    /// Blueprint 1.1: plus Rep Crew's groups, read-only (RepCrewGroups.swift).
    var allGroups: [Conference] { (system?.conferences ?? []) + MemberGroups.shared.approved + RepCrewGroups.shared.conferences }

    /// May you tap Join? Its rule lets you see it, or you were invited or let in.
    func canJoin(_ conference: Conference) -> Bool {
        if passes(conference.rule) { return true }
        guard let me = myKey else { return false }
        return (conference.invited ?? []).contains(me)
    }

    /// Start a member group, or save your edit of one. It waits for a coach either way.
    func saveMemberGroup(_ conference: Conference) async throws {
        let text = String(decoding: try JSONEncoder().encode(conference), as: UTF8.self)
        // B-101.3: the maker saves the group's own record; a later moderator or a co-moderator saves their own copy.
        let creator = MemberGroups.shared.proposal(conference.id)?.creator
        let name = creator == nil || creator == myKey ? "group-\(conference.id.uuidString)" : "group-\(conference.id.uuidString)-\(myKey ?? "")"
        try await Board.saveGroupMail(name, kind: "group", text: text, handle: me?.handle ?? "")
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

    @ObservedObject private var groups = MemberGroups.shared
    private var proposal: MemberGroups.Proposal? { groups.proposal(conference.id) }
    private var isModerator: Bool { proposal?.moderator == session.myKey }
    private var canEdit: Bool { proposal?.canEdit(session.myKey) ?? false }
    private var invited: Bool { session.myKey.map { (conference.invited ?? []).contains($0) } ?? false }

    var body: some View {
        // B-101.3: the moderator role was offered to you.
        if let proposal, let me = session.myKey, proposal.offeredTo == me {
            BatonOfferSection(proposal: proposal)
        }
        if session.isIn(conference) {
            if canEdit {
                Section {
                    NavigationLink { MemberGroupEditor(original: conference) } label: {
                        Label("Edit Group", systemImage: "pencil").font(AppFont.bodyBold)
                    }
                    NavigationLink { GroupModeratorsScreen(id: conference.id) } label: {
                        Label(isModerator ? "Moderators and Pass the Baton" : "Moderators", systemImage: "star.circle").font(AppFont.bodyBold)
                    }
                } footer: {
                    Text(isModerator ? "You moderate this group. A new name or description waits for a coach again."
                                     : "You're a co-moderator. A new name or description waits for a coach again.").font(AppFont.body)
                }
            }
            if !isModerator {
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
            // B-101.4: an invite is never a membership — and No Thanks can block more invites from this group.
            if proposal != nil, invited, let me = session.myKey, !groups.saidNoThanks(conference.id, me) {
                NoThanksSection(conference: conference)
            }
        } else {
            AskToJoinConference(conference: conference)
        }
        // B-101.4: anyone can report a member group (not its own moderators).
        if proposal != nil, !canEdit {
            ReportGroupSection(conference: conference)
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

    private var waiting: [MemberGroups.Proposal] { groups.mine(session.myKey).filter { $0.status != .approved || $0.suspended } }

    var body: some View {
        if !waiting.isEmpty {
            Section {
                ForEach(waiting) { proposal in
                    NavigationLink { MemberGroupEditor(original: proposal.conference) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(proposal.conference.name).font(AppFont.bodyBold)
                            if proposal.suspended {
                                Text("Suspended by a coach").font(AppFont.body).foregroundStyle(.red)
                            } else {
                            switch proposal.status {
                            case .declined(let reason):
                                Text(reason.isEmpty ? "Not approved." : "Not approved: \(reason)").font(AppFont.body).foregroundStyle(.red)
                            default:
                                Text("Pending coach approval").font(AppFont.body).foregroundStyle(.secondary)
                            }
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
    /// Checklist #95 (blueprint 7.2): what the screen opened with, so Back can't throw away typed work.
    @State private var baseline: Conference?
    @State private var askDiscard = false

    private var isNew: Bool { original == nil }
    // REM: checklist #95 (Rep Crew b8c927d), his feedback on Rep Crew 221 (2026-11-08 06:30): "The group i was making
    // REM: accidentally swiped down and dissapeared". Here it's a pushed page, so the Back button and the edge swipe did the
    // REM: same. Once anything is typed or invited, Back asks first; an untouched page goes back as before.
    private var changed: Bool { loaded && baseline != nil && draft != baseline }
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
                // REM: checklist #95, his Rep Crew words: "They need to show samples beforet they get replaced by the creator".
                // REM: The card as it will look, live, with its color and icon standing in for pictures a coach adds later.
                Section {
                    ConferenceCard(conference: preview).frame(height: 200).listRowInsets(EdgeInsets())
                        .accessibilityIdentifier("memberGroupCardPreview")
                } footer: {
                    Text("This is a sample. A coach can add its colors and pictures.").font(AppFont.body)
                }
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
            if !loaded { draft = original ?? Conference(name: ""); baseline = draft; loaded = true }
            roster = try? await BoardRoster.load(session)
        }
        .navigationBarBackButtonHidden(changed)
        .toolbar {
            if changed {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { askDiscard = true }
                        .font(AppFont.body)
                        .accessibilityIdentifier("memberGroupCancel")
                }
            }
        }
        .confirmationDialog(isNew ? "Throw away this group?" : "Throw away your changes?", isPresented: $askDiscard, titleVisibility: .visible) {
            Button(isNew ? "Throw Away Group" : "Throw Away Changes", role: .destructive) { dismiss() }
            Button("Keep Editing", role: .cancel) {}
        }
    }

    /// The draft as its card shows it: a stand-in name until one is typed.
    private var preview: Conference {
        var card = draft
        if name.isEmpty { card.name = "Group name" }
        return card
    }

    private var candidates: [BoardRoster.Person] {
        guard let roster else { return [] }
        let words = search.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return [] }
        let blocked = original.map { groups.blocked($0.id) } ?? []   // B-101.4: they asked for no more invites
        return roster.people.filter { $0.id != session.myKey && !blocked.contains($0.id) && $0.caller.handle.localizedCaseInsensitiveContains(words) }
    }

    private func handle(_ key: String) -> String { roster?.people.first { $0.id == key }?.caller.handle ?? "A member" }

    /// B-101.4: the daily cap counts what you saved today plus what you've added on this screen.
    private var invitesLeftToday: Int {
        let today = Calendar.current.startOfDay(for: .now)
        let savedHere = (original?.invitedOn ?? [:]).values.filter { $0 >= today }.count
        let addedHere = (draft.invitedOn ?? [:]).values.filter { $0 >= today }.count - savedHere
        return max(0, MemberGroups.dailyInviteLimit - groups.invitedToday(by: session.myKey) - addedHere)
    }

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
                    guard invited.count < MemberGroups.inviteLimit, invitesLeftToday > 0 else { return }
                    draft.invited = invited + [person.id]
                    draft.invitedOn = (draft.invitedOn ?? [:]).merging([person.id: .now]) { _, new in new }
                    search = ""
                } label: {
                    Label("Invite \(person.caller.handle)", systemImage: "person.badge.plus").font(AppFont.body)
                }
            }
        } header: {
            Text("Invite (\(invited.count) of \(MemberGroups.inviteLimit))").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            Text(invitesLeftToday > 0
                 ? "An invite is a letter, not a membership. Each person decides whether to join. You can invite \(invitesLeftToday) more today."
                 : "You've reached today's invite limit of \(MemberGroups.dailyInviteLimit). You can invite more tomorrow.").font(AppFont.body)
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
            } else {
                if groups.waiting.isEmpty {
                    Section { EmptyLine("No groups are waiting.", icon: "checkmark.circle") }
                }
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
                CoachGroupReportsSections()   // B-101.4: reports and suspended groups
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
                // B-101.4: never past the group's invite limit, and never to anyone who asked for no more.
                let blocked = groups.blocked(group.id)
                for key in (group.invited ?? []).filter({ !blocked.contains($0) }).prefix(MemberGroups.inviteLimit) {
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
