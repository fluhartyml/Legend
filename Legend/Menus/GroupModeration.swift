//
//  GroupModeration.swift
//  Legend
//
//  B-101.3 / 101.4 (amber sheet), built in Legend 2026-11-14 at his word "yes build them in legend":
//  Pass the Baton, co-moderators, No Thanks, Report a Group, and a coach's Suspend. The records and the rules that
//  read them are in MemberGroups.swift; the record kinds are listed in Board.swift (groupMailKinds).
//  REM: his word 2026-11-06: "if they make a group they moderate the group and can 'pass the baton' off or add
//  REM: co-moderators to help them." Locked with his yes the same day (white-hat shakedown in mind): Pass the Baton waits
//  REM: until the new moderator accepts · every moderator change is logged for the head coach · No Thanks can block future
//  REM: invites from that group · anyone can leave or report a group, and a coach can suspend one.
//  REM: Claude's calls: a co-moderator may edit the group (name, description, invites) like the moderator, and an edit
//  REM: still goes back to a coach; the moderator can't leave without passing the baton first (a group always has one);
//  REM: a report's reason is shown only in the coaches' queue.

import SwiftUI

extension Session {
    /// Offer the moderator role (nil withdraws the offer). It passes only when they accept.
    func offerBaton(_ conference: Conference, to key: String?, handle: String) async throws {
        guard let me = myKey else { return }
        try await Board.saveGroupMail("baton-\(conference.id.uuidString)-\(UUID().uuidString)", kind: "baton",
                                      text: conference.id.uuidString + "\n" + (key ?? ""), handle: self.me?.handle ?? "")
        if let key {
            // You stay in the group as a member after the hand-off: the maker never had a Join of their own, so add it now.
            if !MemberGroups.shared.hasJoined(conference.id, me) {
                try await Board.saveGroupMail("joined-\(conference.id.uuidString)-\(me)", kind: "joined", text: conference.id.uuidString,
                                              handle: self.me?.handle ?? "")
            }
            _ = await MessageCenter().send("\(self.me?.handle ?? "A crew member") would like to pass you the baton: to be the moderator of \(conference.name). Open the group to accept.",
                                           to: key, myKey: me)
            log("%UN offered to pass the baton for the group \(conference.name) to \(handle)")
        } else {
            log("%UN withdrew the baton offer for the group \(conference.name)")
        }
        await MemberGroups.shared.refresh(self)
    }

    /// Take the moderator role you were offered. Your own copy of the group is saved first, so you can edit it.
    func acceptBaton(_ proposal: MemberGroups.Proposal) async throws {
        guard let me = myKey, proposal.offeredTo == me, let offer = proposal.offerRecord else { return }
        try await saveMemberGroupCopyAsModerator(proposal.conference, me: me)
        try await Board.saveGroupMail("batonok-\(proposal.id.uuidString)-\(me)-\(UUID().uuidString)", kind: "batonok",
                                      text: proposal.id.uuidString + "\n" + offer, handle: self.me?.handle ?? "")
        _ = await MessageCenter().send("\(self.me?.handle ?? "A crew member") took the baton: they moderate \(proposal.conference.name) now.",
                                       to: proposal.moderator, myKey: me)
        log("%UN took the baton: moderator of the group \(proposal.conference.name)")
        await MemberGroups.shared.refresh(self)
    }

    private func saveMemberGroupCopyAsModerator(_ conference: Conference, me: String) async throws {
        let text = String(decoding: try JSONEncoder().encode(conference), as: UTF8.self)
        try await Board.saveGroupMail("group-\(conference.id.uuidString)-\(me)", kind: "group", text: text, handle: self.me?.handle ?? "")
    }

    func setCoModerator(_ conference: Conference, _ key: String, handle: String, on: Bool) async throws {
        try await Board.saveGroupMail("comod-\(conference.id.uuidString)-\(UUID().uuidString)", kind: "comod",
                                      text: [conference.id.uuidString, key, on ? "on" : "off"].joined(separator: "\n"),
                                      handle: me?.handle ?? "")
        log(on ? "%UN made \(handle) a co-moderator of the group \(conference.name)"
               : "%UN removed \(handle) as co-moderator of the group \(conference.name)")
        await MemberGroups.shared.refresh(self)
    }

    /// No Thanks to an invite; `block` asks for no more invites from this group.
    func noThanks(_ conference: Conference, block: Bool) async throws {
        guard let me = myKey else { return }
        try await Board.saveGroupMail("nothanks-\(conference.id.uuidString)-\(me)", kind: "nothanks",
                                      text: conference.id.uuidString + "\n" + (block ? "block" : "once"), handle: self.me?.handle ?? "")
        await MemberGroups.shared.refresh(self)
    }

    func reportGroup(_ conference: Conference, reason: String) async throws {
        guard let me = myKey else { return }
        try await Board.saveGroupMail("groupreport-\(conference.id.uuidString)-\(me)", kind: "groupreport",
                                      text: conference.id.uuidString + "\n" + reason, handle: self.me?.handle ?? "")
        log("%UN reported the group \(conference.name)")
        await MemberGroups.shared.refresh(self)
    }

    /// A coach suspends a group, or restores it.
    func suspendGroup(_ proposal: MemberGroups.Proposal, on: Bool) async throws {
        guard let me = myKey, isCoach else { return }
        try await Board.saveGroupMail("groupsuspend-\(proposal.id.uuidString)-\(UUID().uuidString)", kind: "groupsuspend",
                                      text: proposal.id.uuidString + "\n" + (on ? "on" : "off"), handle: self.me?.handle ?? "")
        _ = await MessageCenter().send(on ? "A coach suspended your group \(proposal.conference.name). Only you and the coaches can see it for now."
                                          : "Your group \(proposal.conference.name) is back. Everyone can find it under Groups again.",
                                       to: proposal.moderator, myKey: me)
        log(on ? "%UN suspended the group \(proposal.conference.name)" : "%UN restored the group \(proposal.conference.name)")
        await MemberGroups.shared.refresh(self)
    }
}

// MARK: - Moderators: Pass the Baton and co-moderators

struct GroupModeratorsScreen: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var groups = MemberGroups.shared
    let id: UUID
    @State private var roster: BoardRoster?
    @State private var working = false
    @State private var note: String?

    private var proposal: MemberGroups.Proposal? { groups.proposal(id) }
    private var isModerator: Bool { proposal?.moderator == session.myKey }

    private func handle(_ key: String) -> String { roster?.people.first { $0.id == key }?.caller.handle ?? "A crew member" }

    /// Members who joined, other than the moderator.
    private var members: [BoardRoster.Person] {
        guard let roster, let proposal else { return [] }
        return roster.members(of: proposal.conference).filter { $0.id != proposal.moderator }
            .sorted { $0.caller.handle.localizedCaseInsensitiveCompare($1.caller.handle) == .orderedAscending }
    }

    var body: some View {
        MenuFrame(page: "Moderators") {
            if let proposal {
                Section {
                    Label("Moderator: \(handle(proposal.moderator))", systemImage: "star.fill").font(AppFont.bodyBold)
                    if proposal.coModerators.isEmpty {
                        Text("No co-moderators yet.").font(AppFont.body).foregroundStyle(.secondary)
                    }
                    ForEach(proposal.coModerators.sorted { handle($0) < handle($1) }, id: \.self) { key in
                        HStack {
                            Text(handle(key)).font(AppFont.body)
                            Spacer()
                            if isModerator {
                                Button("Remove") { act { try await session.setCoModerator(proposal.conference, key, handle: handle(key), on: false) } }
                                    .font(AppFont.bodyBold).disabled(working)
                                    .accessibilityLabel("Remove \(handle(key)) as co-moderator")
                            }
                        }
                    }
                } header: { header("Who moderates") } footer: {
                    Text("Co-moderators help: they can edit the group too. A new name or description still waits for a coach.").font(AppFont.body)
                }

                if isModerator {
                    Section {
                        let candidates = members.filter { !proposal.coModerators.contains($0.id) }
                        if candidates.isEmpty {
                            Text("Members who join show up here.").font(AppFont.body).foregroundStyle(.secondary)
                        }
                        ForEach(candidates) { person in
                            Button { act { try await session.setCoModerator(proposal.conference, person.id, handle: person.caller.handle, on: true) } } label: {
                                Label("Add \(person.caller.handle)", systemImage: "person.badge.plus").font(AppFont.body)
                            }
                            .disabled(working)
                        }
                    } header: { header("Add Co-Moderator") }

                    Section {
                        if let offered = proposal.offeredTo {
                            Text("Waiting for \(handle(offered)) to accept.").font(AppFont.body)
                            Button("Withdraw the Offer", role: .destructive) {
                                act { try await session.offerBaton(proposal.conference, to: nil, handle: "") }
                            }
                            .font(AppFont.bodyBold).disabled(working)
                        } else {
                            if members.isEmpty {
                                Text("Members who join show up here.").font(AppFont.body).foregroundStyle(.secondary)
                            }
                            ForEach(members) { person in
                                Button { act { try await session.offerBaton(proposal.conference, to: person.id, handle: person.caller.handle) } } label: {
                                    Label("Offer to \(person.caller.handle)", systemImage: "arrow.right.circle").font(AppFont.body)
                                }
                                .disabled(working)
                            }
                        }
                    } header: { header("Pass the Baton") } footer: {
                        Text("You stay the moderator until they accept. Then they are, and you're a member.").font(AppFont.body)
                    }
                }
                if let note { Section { Text(note).font(AppFont.body).foregroundStyle(.red) } }
            }
        }
        .task {
            roster = try? await BoardRoster.load(session)
            await groups.refresh(session)
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
    }

    private func act(_ work: @escaping () async throws -> Void) {
        Task {
            working = true; note = nil
            do { try await work() } catch { note = Board.explain(error) }
            working = false
        }
    }
}

// MARK: - On a group's page: the baton offer, No Thanks, Report

/// You were offered the moderator role.
struct BatonOfferSection: View {
    @EnvironmentObject private var session: Session
    let proposal: MemberGroups.Proposal
    @State private var working = false
    @State private var note: String?

    var body: some View {
        Section {
            Text("You've been offered the baton: to moderate this group.").font(AppFont.body)
            Button { act() } label: { Label("Accept", systemImage: "star.fill").font(AppFont.bodyBold) }
                .disabled(working)
                .accessibilityIdentifier("acceptBaton")
            if let note { Text(note).font(AppFont.body).foregroundStyle(.red) }
        } header: {
            Text("Pass the Baton").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            Text("Not interested? Leave it. The offer stays until it's withdrawn.").font(AppFont.body)
        }
    }

    private func act() {
        Task {
            working = true; note = nil
            do { try await session.acceptBaton(proposal) } catch { note = Board.explain(error) }
            working = false
        }
    }
}

/// You were invited and haven't joined: No Thanks, with or without more invites.
struct NoThanksSection: View {
    @EnvironmentObject private var session: Session
    let conference: Conference
    @State private var block = true
    @State private var working = false
    @State private var note: String?

    var body: some View {
        Section {
            Toggle(isOn: $block) { Text("Don't invite me to this group again").font(AppFont.body) }
            Button("No Thanks") {
                Task {
                    working = true; note = nil
                    do { try await session.noThanks(conference, block: block) } catch { note = Board.explain(error) }
                    working = false
                }
            }
            .font(AppFont.bodyBold).disabled(working)
            if let note { Text(note).font(AppFont.body).foregroundStyle(.red) }
        } footer: {
            Text("You can still join later if you change your mind.").font(AppFont.body)
        }
    }
}

/// Anyone but its moderators can report a member group to the coaches.
struct ReportGroupSection: View {
    @EnvironmentObject private var session: Session
    let conference: Conference
    @State private var reason = ""
    @State private var open = false
    @State private var working = false
    @State private var note: String?

    var body: some View {
        Section {
            if open {
                TextField("What's wrong?", text: $reason, axis: .vertical).font(AppFont.body).lineLimit(2...5)
                Button("Send Report", role: .destructive) {
                    Task {
                        working = true; note = nil
                        do {
                            try await session.reportGroup(conference, reason: reason.trimmingCharacters(in: .whitespacesAndNewlines))
                            note = "Sent. The coaches will look at it."
                            open = false
                        } catch { note = Board.explain(error) }
                        working = false
                    }
                }
                .font(AppFont.bodyBold)
                .disabled(working || reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } else {
                Button { open = true } label: { Label("Report Group", systemImage: "flag").font(AppFont.body) }
            }
            if let note { Text(note).font(AppFont.body) }
        } footer: {
            Text("Only the coaches see a report.").font(AppFont.body)
        }
    }
}

// MARK: - The coaches: reports and suspended groups

struct CoachGroupReportsSections: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var groups = MemberGroups.shared
    @State private var working = false
    @State private var note: String?

    var body: some View {
        if !groups.reports.isEmpty {
            Section {
                ForEach(groups.reports, id: \.report.id) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.proposal.conference.name).font(AppFont.bodyBold)
                        Text(MemberGroups.reason(item.report)).font(AppFont.body)
                        Text("Reported by \(item.report.handle.isEmpty ? "a member" : item.report.handle)").font(AppFont.body).foregroundStyle(.secondary)
                    }
                    Button("Suspend \(item.proposal.conference.name)", role: .destructive) { act { try await session.suspendGroup(item.proposal, on: true) } }
                        .font(AppFont.bodyBold).disabled(working)
                }
            } header: { header("Reported groups") }
        }
        if !groups.suspended.isEmpty {
            Section {
                ForEach(groups.suspended) { proposal in
                    HStack {
                        Text(proposal.conference.name).font(AppFont.body)
                        Spacer()
                        Button("Restore") { act { try await session.suspendGroup(proposal, on: false) } }
                            .font(AppFont.bodyBold).disabled(working)
                            .accessibilityLabel("Restore \(proposal.conference.name)")
                    }
                }
            } header: { header("Suspended groups") } footer: {
                Text("A suspended group is hidden from everyone but its moderators and the coaches.").font(AppFont.body)
            }
        }
        if let note { Section { Text(note).font(AppFont.body).foregroundStyle(.red) } }
    }

    private func header(_ text: String) -> some View {
        Text(text).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
    }

    private func act(_ work: @escaping () async throws -> Void) {
        Task {
            working = true; note = nil
            do { try await work() } catch { note = Board.explain(error) }
            working = false
        }
    }
}
