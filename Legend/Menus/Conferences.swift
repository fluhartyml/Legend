//
//  Conferences.swift
//  Legend
//
//  Conferences: groups of users, each with its own rule. Everyone whose level and flags pass a group's rule is in it.
//  Sysop Menu → Conference Menu makes them; Users Menu → Conferences shows the ones you're in and who's there.
//  REM: his words, 2026-11-01: "'conferences' are the thing we were looking for to metephorically group the church groups
//  from the mall walkers to the exercise junkies" · "we should add a conference system so we can group users perhaps by
//  interests or geolocation" · "build the conference system and we can have a conference menu child from the sysop menu".
//  REM: interests and places arrive as flags (a survey answer sets G for gym, TX for Texas), so a rule like "G and TX"
//  groups them. His word: location is a ZIP asked once, never tracking ("i dont want to 'follow' them").
//  REM: Renegade's conferences were joined by ACS too (CONFRENC.DAT); Legend has no "join" step: pass the rule, you're in.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

struct Conference: Codable, Equatable, Identifiable {
    var id = UUID()
    var name = "New Group"
    var about = ""
    var icon = "person.3.sequence.fill"
    /// Who's in it (AccessRule). Empty = everyone on the board.
    var rule = ""
    /// Its home page's color and font (amber 281, ConferenceHome.swift). Optional, so conferences saved before still load.
    var theme: String?
    var font: String?
    /// Callers the Sysop invited or let in (amber 281 part 2): in it whatever the rule says. Optional, so older ones load.
    var invited: [String]?
    /// When the head coach added it, for the sign-in routine's New Groups (GV-128). Optional: groups made before have none.
    var created: Date? = Date()
}

/// Everyone on the board with their level and flags, read once, so any rule can be tried against them.
struct BoardRoster {
    struct Person: Identifiable {
        let caller: Caller
        let level: Int
        let flags: Set<String>
        var id: String { caller.id }
        var zip: String? { caller.zip }
    }

    var people: [Person] = []

    func members(_ rule: String) -> [Person] {
        people.filter { AccessRule.allows(rule, level: $0.level, flags: $0.flags, zip: $0.zip) }
    }

    /// Its rule's members, plus the ones the Sysop invited or let in (amber 281 part 2).
    func members(of conference: Conference) -> [Person] {
        let invited = Set(conference.invited ?? [])
        return people.filter { invited.contains($0.id) || AccessRule.allows(conference.rule, level: $0.level, flags: $0.flags, zip: $0.zip) }
    }

    /// Same sums as your own level and flags (Session.refreshAccess), done for everyone.
    @MainActor static func load(_ session: Session) async throws -> BoardRoster {
        guard let key = session.myKey, let system = session.system else { return BoardRoster() }
        let callers = try await Board.allCallers().filter { !session.hidden.contains($0.id) }
        let keys = callers.map(\.id)
        let access = try await Board.access(keys, sysop: system.sysop, myKey: key)
        let validated = try await Board.validated(keys, sysop: system.sysop, myKey: key)
        let people = callers.map { caller -> Person in
            let earned = Earned.level(applied: true, zipVerified: caller.zipVerified, sysopValidated: validated.contains(caller.id),
                                      coSysop: system.coSysops.contains(caller.id), sysop: system.sysop == caller.id)
            let set = access[caller.id] ?? CallerAccess()
            return Person(caller: caller, level: max(earned, set.level), flags: Set(SurveyFlag.combined(caller.flags, set.flags)))
        }
        return BoardRoster(people: people.sorted { $0.caller.handle.localizedCaseInsensitiveCompare($1.caller.handle) == .orderedAscending })
    }
}

// MARK: Users Menu → Conferences

struct ConferencesScreen: View {
    @EnvironmentObject private var session: Session

    private var mine: [Conference] { (session.system?.conferences ?? []).filter { session.isIn($0) } }

    var body: some View {
        MenuFrame(page: "Groups") {
            // REM: amber 281: swipe between your conferences (ConferenceHome.swift). Amber 282: the board is the parent, no card.
            ConferencePager(conferences: mine)
            Section {
                if mine.isEmpty {
                    Text("You're not in a group yet.").font(AppFont.body).foregroundStyle(.secondary)
                }
                ForEach(mine) { conference in
                    NavigationLink { ConferenceScreen(conference: conference) } label: {
                        MenuRow(title: conference.name, icon: conference.icon)
                    }
                }
                NavigationLink { FindConferencesScreen() } label: {
                    Label("Find a Group", systemImage: "magnifyingglass").font(AppFont.bodyBold)
                }
                .accessibilityIdentifier("findConference")
            } footer: {
                Text("The head coach sets who's in each one.").font(AppFont.body)
            }
            // REM: amber 160 / 160.1 (Rep Crew 220: "Why isnt there a plus? How do you make a group?"): a + on this list for
            // REM: whoever may make one. In Legend that's the Sysop (Conferences = Groups, his word 2026-11-08), so the Sysop
            // REM: sees New Conference here; everyone else sees the footer above.
            if session.isSysop {
                Section {
                    NavigationLink { ConferenceEditor() } label: {
                        Label("New Group", systemImage: "plus.circle.fill").font(AppFont.bodyBold)
                    }
                    .accessibilityIdentifier("newConference")
                }
            }
        }
    }
}

/// One conference's home page: its card, what it's about, and who's in it (amber 281: Rep Crew's group home page).
struct ConferenceScreen: View {
    @EnvironmentObject private var session: Session
    let conference: Conference
    @State private var roster: BoardRoster?
    @State private var problem: String?

    var body: some View {
        MenuFrame(page: conference.name) {
            Section {
                ConferenceCard(conference: conference).frame(height: 220).listRowInsets(EdgeInsets())
                if !conference.about.isEmpty {
                    Text(conference.about).font(AppFont.body).fontDesign(conference.fontChoice.design).foregroundStyle(.primary)
                }
            }
            if session.isIn(conference) {
                MemberSection(roster: roster, conference: conference, problem: problem)
            } else {
                AskToJoinConference(conference: conference)   // amber 281 part 2
            }
        }
        .tint(conference.themeChoice.color)
        .task {
            do { roster = try await BoardRoster.load(session) } catch { problem = Board.explain(error) }
        }
    }
}

private struct MemberSection: View {
    @EnvironmentObject private var session: Session
    let roster: BoardRoster?
    let conference: Conference
    let problem: String?

    var body: some View {
        Section {
            if let problem {
                Text(problem).font(AppFont.body).foregroundStyle(.red)
            } else if let roster {
                let members = roster.members(of: conference)
                if members.isEmpty { EmptyLine("Nobody yet.", icon: "person.2") }
                ForEach(members) { person in
                    Text(person.id == session.myKey ? "\(person.caller.handle) (you)" : person.caller.handle).font(AppFont.bodyBold)
                }
            } else {
                ProgressView()
            }
        } header: {
            Text(roster.map { "Members (\($0.members(of: conference).count))" } ?? "Members")
                .font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
    }
}

// MARK: Sysop Menu → Conference Menu

struct ConferenceEditor: View {
    @EnvironmentObject private var session: Session
    @State private var conferences: [Conference] = []
    @State private var roster: BoardRoster?
    @State private var loaded = false
    @State private var working = false
    @State private var note: String?
    @State private var problem: String?

    var body: some View {
        MenuFrame(page: "Group Setup") {
            if !session.isSysop {
                Section { Text("Only the head coach makes groups.").font(AppFont.body) }
            } else {
                Section {
                    ForEach($conferences) { $conference in
                        NavigationLink { ConferencePage(conference: $conference, roster: roster) } label: {
                            HStack {
                                MenuRow(title: conference.name, icon: conference.icon)
                                if let roster { Text("\(roster.members(of: conference).count)").font(AppFont.body).foregroundStyle(.secondary) }
                            }
                        }
                    }
                    .onMove { conferences.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { conferences.remove(atOffsets: $0) }
                    Button {
                        conferences.append(Conference())
                    } label: {
                        Label("Add Group", systemImage: "plus.circle.fill").font(AppFont.bodyBold)
                    }
                } header: {
                    Text("Groups, in order").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                } footer: {
                    Text("Everyone whose level, ZIP and flags pass a group's rule is in it. Example: zip 775 and G (ZIP codes starting 775, with the G flag). The number is how many are in it now.")
                        .font(AppFont.body)
                }
                Section {
                    AutosaveStatus(working: working, dirty: conferences != (session.system?.conferences ?? []), ready: !hasBadRule,
                                   notReady: "Not saved: fix the rule marked in red.")
                } footer: {
                    if let problem {
                        Text(problem).font(AppFont.body).foregroundStyle(.red)
                    }
                }
            }
        }
        #if os(iOS)
        .environment(\.editMode, .constant(.active))
        #endif
        .autosave($conferences, dirty: loaded && conferences != (session.system?.conferences ?? []), ready: !hasBadRule) { await save() }
        .task {
            if !loaded { conferences = session.system?.conferences ?? []; loaded = true }
            roster = try? await BoardRoster.load(session)
        }
    }

    private var hasBadRule: Bool { conferences.contains { AccessRule.problem($0.rule) != nil } }

    private func save() async {
        guard var info = session.system else { return }
        working = true
        problem = nil
        note = nil
        do {
            try await Board.saveConferences(conferences)
            info.conferences = conferences
            session.systemChanged(info)
            note = "Saved for the whole system."
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }
}

/// One conference, as the Sysop sets it up, with who its rule takes in right now.
private struct ConferencePage: View {
    @Binding var conference: Conference
    let roster: BoardRoster?

    var body: some View {
        MenuFrame(page: conference.name) {
            Section {
                TextField("Name", text: $conference.name).font(AppFont.body)
                TextField("What it's about", text: $conference.about, axis: .vertical).font(AppFont.body).lineLimit(2...6)
                TextField("Icon (SF Symbol name)", text: $conference.icon)
                    .font(AppFont.body).monospaced().capitalizeOnPhone(.never).autocorrectionDisabled()
            } header: {
                Text("Group").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            }
            ConferenceLookSection(conference: $conference)   // amber 281
            Section {
                RuleField(title: "Who's in it (empty = everyone)", rule: $conference.rule)
            } header: {
                Text("Rule").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                Text("Interests and places come from survey answers as flags. Save on Group Setup.").font(AppFont.body)
            }
            // REM: an unreadable rule takes in nobody, same as everywhere else.
            ConferenceInvites(conference: $conference, roster: roster)   // amber 281 part 2
            MemberSection(roster: roster, conference: conference, problem: nil)
        }
    }
}
