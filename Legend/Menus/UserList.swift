//
//  UserList.swift
//  Legend
//
//  Renegade's OU: everyone on the board, by handle and real name. Tap a user to report or block them.
//  REM: his word, 2026-10-31: "add report and block for users". The User List came first because a user couldn't
//  see anyone else yet, so there was nowhere for the buttons to go (Claude's proposal; he said "sounds like a start").
//  REM: a block hides that user from you everywhere and is never shown to them. A report goes to the Sysop alone.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

struct UserList: View {
    @EnvironmentObject private var session: Session
    @State private var callers: [Caller] = []
    @State private var loading = true
    @State private var problem: String?
    @State private var verified: Set<String> = []

    // REM: his word, 2026-11-02: a block means "dead to me" both ways, so someone who blocked you isn't listed either.
    // REM: amber 255 (checklist #45, Rep Crew 8acf247 … 98ddd47): Rep Crew's Crew Directory puts the Head Coach on top and
    // REM: lists everyone. Legend's User List already lists everyone; the Sysop now heads it, and each row shows the user
    // REM: number (amber 250). Rep Crew's per-person cards and preferred-contact button stay out, Claude's call by the tie
    // REM: breaker ("legend bbs is the tie breaker"): Legend's list is Renegade's OU rows, and FaceTime/iMessage already
    // REM: have their own directory on the Comms tab.
    // REM: ⚠️ SUPERSEDED 2026-11-27 21:3x by his "yes build both in legend" (checklist #45): the cards and the preferred-contact
    // REM: button came over (PreferredContact.swift). Rows below are now one card per person.
    #if !os(tvOS)
    /// Checklist #45: what you can read of each person's contact details, for their preferred-way button.
    @State private var contacts: [String: LegendContact] = [:]
    #endif
    private var shown: [Caller] {
        let sysop = session.system?.sysop
        let listed = callers.filter { !session.hidden.contains($0.id) }
        return listed.filter { $0.id == sysop } + listed.filter { $0.id != sysop }
    }
    private var numbers: [String: Int] { Board.userNumbers(callers, sysop: session.system?.sysop) }
    private var blockedCallers: [Caller] { callers.filter { session.blocked.contains($0.id) } }

    var body: some View {
        MenuFrame(page: "Crew List") {
            if loading {
                Section { ProgressView() }
            } else {
                if shown.isEmpty && problem == nil {
                    Section { EmptyLine("No crew members yet.", icon: "person.3") }
                }
                // REM: checklist #45 (Rep Crew CrewDirectory.swift), his "yes build both in legend" 2026-11-27 21:3x. His Rep
                // REM: Crew words 2026-10-23: "the contacts arnt cards they are one list" — a Section per person is what makes each
                // REM: one its own rounded card. The name opens their page; under it, one full-width button for THEIR preferred
                // REM: way, which starts it straight away (no preference, or an address you can't read → no button).
                ForEach(shown) { caller in
                    Section {
                        NavigationLink { UserCard(caller: caller) } label: { row(caller) }
                            .setAccessLevelMenu(key: caller.id, handle: caller.handle)   // amber 263, Sysop only
                        #if !os(tvOS)
                        if caller.id != session.myKey, contacts[caller.id]?.link != nil {
                            PreferredContactButton(contact: contacts[caller.id])
                        }
                        #endif
                    }
                }
                if !blockedCallers.isEmpty {
                    Section {
                        ForEach(blockedCallers) { caller in
                            NavigationLink { UserCard(caller: caller) } label: { row(caller) }
                        }
                    } header: {
                        Text("Blocked").font(AppFont.body)
                    } footer: {
                        Text("Only you see this list. Tap someone to unblock them.").font(AppFont.body)
                    }
                }
            }
            if let problem {
                Section { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            }
        }
        .refreshable { await load() }
        .task { if loading { await load() }; await session.loadSealedNames() }
    }

    private func row(_ caller: Caller) -> some View {
        HStack(spacing: 12) {
            CallerAvatar(key: caller.id, size: 56)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(caller.id == session.myKey ? "\(caller.handle) (you)" : caller.handle).font(AppFont.bodyBold)
                    VerifiedSeal(on: verified.contains(caller.id))   // amber 256
                }
                if !session.realName(of: caller).isEmpty {
                    Text(session.realName(of: caller)).font(AppFont.body).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if caller.id == session.system?.sysop { Text("Head Coach").font(AppFont.bodyBold) }
                if let number = numbers[caller.id] {
                    Text("Crew member \(Board.numberText(number))").font(AppFont.body).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func load() async {
        problem = nil
        do {
            callers = try await Board.allCallers()
            verified = await session.verified(callers.map(\.id))
            #if !os(tvOS)
            contacts = await LegendContact.load(callers.filter { $0.id != session.myKey && !session.blocked.contains($0.id) })
            #endif
        } catch {
            problem = Board.explain(error)
        }
        loading = false
    }
}

/// One user, as another user sees them: who they are, Report, and Block.
struct UserCard: View {
    @EnvironmentObject private var session: Session
    let caller: Caller
    @State private var reason = ""
    @State private var working = false
    @State private var note: String?
    @State private var problem: String?

    private var isMe: Bool { caller.id == session.myKey }
    private var isBlocked: Bool { session.blocked.contains(caller.id) }

    var body: some View {
        MenuFrame(page: caller.handle) {
            // REM: his word, 2026-11-01: a user's public page is two frames, profile above and their feed below,
            // the same page they see on their own Feed tab.
            ProfileFrame(caller: caller)
            // REM: GV-113.2: the public challenges they're on now (ExercisingNow.swift).
            if !isBlocked { CurrentSession(caller: caller) }
            if !isMe && !isBlocked { FollowControls(caller: caller) }
            // REM: amber 100: quick private messages (Mail/Messages.swift).
            if !isMe && !isBlocked { SendMessageLink(caller: caller) }
            #if !os(tvOS)
            // REM: amber 257: one card to your contacts (ContactCards.swift).
            if !isMe && !isBlocked { SaveContactButton(caller: caller) }
            #endif
            FeedFrame(kind: .page(caller))

            if !isMe {
                Section {
                    TextField("What happened?", text: $reason, axis: .vertical)
                        .font(AppFont.body)
                        .lineLimit(3...8)
                    Button { Task { await report() } } label: {
                        HStack {
                            Text("Report \(caller.handle)").font(AppFont.bodyBold)
                            Spacer()
                            if working { ProgressView() }
                        }
                    }
                    .disabled(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || working)
                } header: {
                    Text("Report").font(AppFont.body)
                } footer: {
                    Text("Only the head coach reads reports. \(caller.handle) isn't told who sent it.").font(AppFont.body)
                }

                Section {
                    Button(role: isBlocked ? nil : .destructive) { Task { await toggleBlock() } } label: {
                        Text(isBlocked ? "Unblock \(caller.handle)" : "Block \(caller.handle)").font(AppFont.bodyBold)
                    }
                    .disabled(working)
                } header: {
                    Text("Block").font(AppFont.body)
                } footer: {
                    Text(isBlocked
                         ? "You don't see \(caller.handle) on \(Client.place). They aren't told."
                         : "You and \(caller.handle) won't see each other on \(Client.place) anymore. They aren't told.")
                        .font(AppFont.body)
                }
            }

            if let note {
                Section { Text(note).font(AppFont.body).foregroundStyle(.secondary) }
            }
            if let problem {
                Section { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            }
        }
    }

    private func report() async {
        working = true
        problem = nil
        note = nil
        do {
            try await Board.sendReport(on: caller, from: session.me?.handle ?? "",
                                       reason: reason.trimmingCharacters(in: .whitespacesAndNewlines))
            session.log("%UN reported \(caller.handle)")
            reason = ""
            note = "Sent. The head coach will read it."
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }

    private func toggleBlock() async {
        working = true
        problem = nil
        note = nil
        let on = !isBlocked
        do {
            try await session.setBlocked(caller.id, on)
            note = on ? "\(caller.handle) is blocked." : "\(caller.handle) is unblocked."
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }
}
