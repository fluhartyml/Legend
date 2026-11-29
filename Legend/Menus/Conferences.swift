//
//  Conferences.swift
//  Legend
//
//  Conferences: groups of users. A group's rule decides who may join it; nobody is in one until they tap Join (Legend 202,
//  MemberGroups.swift). Members start their own groups too, approved by a coach.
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
    /// When each invite was added to a member's group (B-101.4: a daily invite cap). Optional, so older ones load.
    var invitedOn: [String: Date]?
    /// When the head coach added it, for the sign-in routine's New Groups (GV-128). Optional: groups made before have none.
    var created: Date? = Date()
    /// REM: his word 2026-11-28 17:4x: "not of every group, of the group i make or join" — whoever made it is in it.
    /// Optional: groups made before have none, and only the head coach could make them, so those fall back to the head coach.
    var creator: String?
    /// Blueprint 1.1: set only on a group read from Rep Crew (its Rep Crew ID, group.<UUID>), with its leader and challenges.
    /// Optional, so older saves still load. Read-only: Legend never writes these back to Rep Crew.
    var repCrewGroupID: String?
    var leaderID: String?
    var leaderName: String?
    var challengeIDs: [String]?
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
    /// The head coach, for groups made in Group Setup before `creator` was kept.
    var sysop: String?

    func members(_ rule: String) -> [Person] {
        people.filter { AccessRule.allows(rule, level: $0.level, flags: $0.flags, zip: $0.zip) }
    }

    /// Who's in it: everyone who tapped Join (or asked and was let in) and may join by its rule or an invite, plus whoever
    /// started it. Legend 202: nobody is put in a group without asking.
    @MainActor func members(of conference: Conference) -> [Person] {
        let invited = Set(conference.invited ?? [])
        let groups = MemberGroups.shared
        let moderator = groups.moderator(of: conference.id)
        let maker = conference.creator ?? (conference.repCrewGroupID == nil ? sysop : nil)
        let joined = groups.joiners(conference.id)
        return people.filter {
            $0.id == moderator || $0.id == maker || (joined.contains($0.id)
                && (invited.contains($0.id) || AccessRule.allows(conference.rule, level: $0.level, flags: $0.flags, zip: $0.zip)))
        }
    }

    /// Same sums as your own level and flags (Session.refreshAccess), done for everyone.
    @MainActor static func load(_ session: Session) async throws -> BoardRoster {
        guard let key = session.myKey, let system = session.system else { return BoardRoster() }
        let callers = try await Board.allCallers().filter { !session.hidden.contains($0.id) }
        let keys = callers.map(\.id)
        let access = try await Board.access(keys, sysop: system.sysop, myKey: key)
        let validated = try await Board.validated(keys, sysop: system.sysop, myKey: key)
        let steps = await EarnedSteps.load(keys, myKey: key)   // checklist #52
        let people = callers.map { caller -> Person in
            let earned = Earned.level(applied: true, zipVerified: caller.zipVerified, sysopValidated: validated.contains(caller.id),
                                      coSysop: system.coSysops.contains(caller.id), sysop: system.sysop == caller.id,
                                      joined: steps.joined.contains(caller.id), led: steps.led.contains(caller.id))
            let set = access[caller.id] ?? CallerAccess()
            return Person(caller: caller, level: max(earned, set.level), flags: Set(SurveyFlag.combined(caller.flags, set.flags)))
        }
        return BoardRoster(people: people.sorted { $0.caller.handle.localizedCaseInsensitiveCompare($1.caller.handle) == .orderedAscending },
                           sysop: system.sysop)
    }
}

// MARK: Users Menu → Conferences

struct ConferencesScreen: View {
    @EnvironmentObject private var session: Session

    private var mine: [Conference] { session.allGroups.filter { session.isIn($0) } }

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
                Text("Join any group from Find a Group.").font(AppFont.body)
            }
            MyPendingGroupsSection()
            // REM: amber 160 / 160.1 (Rep Crew 220: "Why isnt there a plus? How do you make a group?"): a + on this list for
            // REM: whoever may make one. In Legend that's the Sysop (Conferences = Groups, his word 2026-11-08), so the Sysop
            // REM: sees New Conference here; everyone else sees the footer above.
            // REM: Legend 202 (B-101.2, his word 2026-11-13): any member with a verified email starts a group; a coach approves it.
            Section {
                NavigationLink { MemberGroupEditor() } label: {
                    Label("Start a Group", systemImage: "plus.circle.fill").font(AppFont.bodyBold)
                }
                .accessibilityIdentifier("startGroup")
                if session.isCoach {
                    NavigationLink { GroupApprovalQueue() } label: {
                        Label("Groups to Approve (\(MemberGroups.shared.waiting.count))", systemImage: "checkmark.seal").font(AppFont.bodyBold)
                    }
                    .accessibilityIdentifier("groupsToApprove")
                }
                if session.isSysop {
                    NavigationLink { ConferenceEditor() } label: {
                        Label("Group Setup", systemImage: "gearshape").font(AppFont.bodyBold)
                    }
                    .accessibilityIdentifier("newConference")
                }
            } footer: {
                if !session.emailVerified && !session.isCoach {
                    Text("Verify your email in Settings to start a group.").font(AppFont.body)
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
            if let groupID = conference.repCrewGroupID {
                // Blueprint 1.1: a Rep Crew group, read-only. Its leader and members come from Rep Crew's own records.
                // Blueprint 5.7: joining it from Legend is Ask to Join, answered by its leader (Legend-only records).
                RepCrewGroupSection(conference: conference, groupID: groupID)
            } else {
                if session.isIn(conference) {
                    MemberSection(roster: roster, conference: conference, problem: problem)
                }
                JoinGroupSection(conference: conference)   // Join, Leave, Ask to Join (amber 281 part 2), or Edit Group
            }
        }
        .tint(conference.themeChoice.color)
        .task {
            guard !conference.isRepCrewGroup else { return }
            do { roster = try await BoardRoster.load(session) } catch { problem = Board.explain(error) }
        }
    }
}

/// A Rep Crew group's leader and members, as Rep Crew lists them.
private struct RepCrewGroupSection: View {
    let conference: Conference
    let groupID: String
    @ObservedObject private var groups = RepCrewGroups.shared

    var body: some View {
        GroupTodaySection(groupID: groupID)   // Blueprint 3.4: the page opens on who checked off today.
        Section {
            Label(conference.leaderName ?? "Crew leader", systemImage: "star.fill").font(AppFont.bodyBold)
        } header: {
            Text("Leader").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
        GroupScheduleSection(conference: conference, groupID: groupID)
        GroupWeekPlansSection(groupID: groupID)   // Blueprint 2.2
        GroupLeaderboardSection(conference: conference, groupID: groupID)   // Blueprint 3.5
        GroupThreadsSection(conference: conference, groupID: groupID)   // Blueprint 4.1 / 4.2 (C-008)
        GroupJoinSection(conference: conference, groupID: groupID)      // Blueprint 5.7 (D-008)
        // Blueprint 1.2 (C-003): the group's challenges; tapping one opens its board. No Ask to Join on Smitty's
        // challenges yet (joining is blueprint 1.5).
        Section {
            if let list = groups.challenges[groupID] {
                if list.isEmpty { EmptyLine("No challenges yet.", icon: "flag") }
                ForEach(list) { challenge in
                    NavigationLink { SharedBoardScreen(challenge: challenge, showsJoin: false) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(challenge.title).font(AppFont.bodyBold)
                            Text(challenge.status).font(AppFont.body).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
            } else {
                ProgressView()
            }
        } header: {
            Text("Challenges").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
        .task { await groups.loadChallenges(conference) }
        Section {
            if let names = groups.members[groupID] {
                if names.isEmpty { EmptyLine("Nobody yet.", icon: "person.2") }
                ForEach(names, id: \.self) { Text($0).font(AppFont.bodyBold) }
            } else {
                ProgressView()
            }
        } header: {
            Text(groups.members[groupID].map { "Members (\($0.count))" } ?? "Members")
                .font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
        .task { await groups.loadMembers(groupID) }
    }
}

/// Blueprint 5.7 (D-008): ask to join a group; its leader (not the head coach) approves or declines.
private struct GroupJoinSection: View {
    let conference: Conference
    let groupID: String
    @EnvironmentObject private var session: Session
    @ObservedObject private var groups = RepCrewGroups.shared
    @State private var standing: RepCrewGroups.JoinStanding?
    @State private var requests: [RepCrewGroups.GroupJoinRequest] = []
    @State private var working = false
    @State private var problem: String?

    private var isLeader: Bool { groups.myCrewID != nil && groups.myCrewID == conference.leaderID }
    private var isIn: Bool { groups.mine.contains(groupID) }
    private var myName: String { session.me?.handle ?? "Crew member" }

    var body: some View {
        if isLeader {
            Section {
                if requests.isEmpty { EmptyLine("Nobody is asking to join.", icon: "person.badge.plus") }
                ForEach(requests) { request in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(request.name).font(AppFont.bodyBold)
                        HStack(spacing: 20) {
                            Button("Approve") { Task { await answer(request, approve: true) } }.font(AppFont.bodyBold)
                                .accessibilityIdentifier("approveGroupJoin")
                            Button("Decline") { Task { await answer(request, approve: false) } }.font(AppFont.bodyBold)
                        }
                        .buttonStyle(.borderless)
                        .disabled(working)
                    }
                    .padding(.vertical, 4)
                }
                if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            } header: {
                Text("Asking to Join").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            }
            .task { await groups.loadMembers(groupID); requests = await groups.joinRequests(groupID) }
        } else if !isIn {
            Section {
                switch standing {
                case nil:
                    ProgressView()
                case .asked:
                    Text("You asked to join. The group's leader will answer.").font(AppFont.body)
                case .canAsk, .declined:
                    if standing == .declined {
                        Text("The leader didn't approve your last ask. You can ask again.").font(AppFont.body).foregroundStyle(.secondary)
                    }
                    Button { Task { await ask() } } label: {
                        Label("Ask to Join", systemImage: "person.badge.plus").font(AppFont.bodyBold)
                    }
                    .disabled(working)
                    .accessibilityIdentifier("askToJoinGroup")
                }
                if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            } footer: {
                Text("The group's leader gets your ask and approves or declines it. You'll get a notice when you're in.").font(AppFont.body)
            }
            .task { standing = await groups.joinStanding(groupID) }
        }
    }

    private func ask() async {
        working = true
        do { try await groups.askToJoin(conference, name: myName); standing = .asked; problem = nil }
        catch { problem = "Couldn't send your ask: \(error.localizedDescription)" }
        working = false
    }

    private func answer(_ request: RepCrewGroups.GroupJoinRequest, approve: Bool) async {
        working = true
        do {
            try await groups.answer(request, groupID: groupID, approve: approve, leaderName: myName)
            requests.removeAll { $0.id == request.id }
            problem = nil
        } catch {
            problem = "Couldn't send your answer: \(error.localizedDescription)"
        }
        working = false
    }
}

/// Blueprint 3.4 (C-006, C-007): first on a group's page, for every member: who has checked off today on each of the
/// group's running challenges. Same text and load as the leader's Home section (CrewLeaderSection.swift).
private struct GroupTodaySection: View {
    let groupID: String
    @ObservedObject private var groups = RepCrewGroups.shared
    /// challenge ID → (who's done today, how many are on the board).
    @State private var today: [String: (done: [String], total: Int)] = [:]

    private var running: [SharedChallenge] { (groups.challenges[groupID] ?? []).filter { $0.dayNumber != nil } }

    var body: some View {
        Section {
            if groups.challenges[groupID] == nil {
                ProgressView()
            } else if running.isEmpty {
                EmptyLine("No challenge running today.", icon: "flag")
            }
            ForEach(running) { challenge in
                VStack(alignment: .leading, spacing: 4) {
                    Text(challenge.title).font(AppFont.bodyBold)
                    Text(text(challenge)).font(AppFont.body).foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("Today").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
        .task(id: running.map(\.id).joined()) { await load() }
    }

    private func text(_ challenge: SharedChallenge) -> String {
        guard let found = today[challenge.id] else { return "Checking today's board…" }
        if found.done.isEmpty { return "No one has finished today yet · \(found.total) on the board" }
        return "\(found.done.count) of \(found.total) done today: \(found.done.joined(separator: ", "))"
    }

    private func load() async {
        guard let key = await SharedChallenges.crewKey() else { return }
        for challenge in running {
            guard let day = challenge.dayNumber else { continue }
            let rows = await SharedChallenges.standings(challenge, day: day, crewKey: key).filter { !$0.disqualified }
            today[challenge.id] = (rows.filter(\.complete).map { $0.name.isEmpty ? "A member" : $0.name }, rows.count)
        }
    }
}

/// Blueprint 3.5 (C-006): a group leaderboard, off by default; the leader turns it on.
/// REM: Smitty said "not really like a leaderboard", so it starts off. When on it follows his Q4 ruling (locked 2026-11-26
/// REM: 19:23, which replaces C-006's "resets each morning"): members rank by points (Rewards.swift cards), nothing resets
/// REM: automatically, and a "This Week" view counts only this week (it never subtracts). No places or medals (his
/// REM: 2026-10-22 rule; Rewards REM "No place labels").
private struct GroupLeaderboardSection: View {
    let conference: Conference
    let groupID: String
    @ObservedObject private var groups = RepCrewGroups.shared
    @State private var cards: [String: RewardCard] = [:]
    @State private var thisWeek = false
    @State private var problem: String?

    private var isLeader: Bool { groups.myCrewID != nil && groups.myCrewID == conference.leaderID }
    private var isOn: Bool { groups.leaderboards.contains(groupID) }

    private var rows: [(name: String, points: Int)] {
        let week = Rewards.weekKey(.now)
        return (groups.memberIDs[groupID] ?? [:]).map { id, name in
            let card = cards[id] ?? RewardCard()
            return (name, thisWeek ? (card.week == week ? card.weekPoints : 0) : card.total)
        }
        .sorted { $0.points != $1.points ? $0.points > $1.points : $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        if isLeader || isOn {
            Section {
                if isLeader {
                    Toggle(isOn: Binding(get: { isOn }, set: { on in
                        Task {
                            do { try await groups.saveLeaderboard(groupID, on: on); problem = nil }
                            catch { problem = "Couldn't save it: \(error.localizedDescription)" }
                        }
                    })) {
                        Text("Group Leaderboard").font(AppFont.bodyBold)
                    }
                }
                if isOn {
                    Picker(selection: $thisWeek) {
                        Text("All Time").tag(false)
                        Text("This Week").tag(true)
                    } label: {
                        Text("Points").font(AppFont.bodyBold)
                    }
                    .pickerStyle(.segmented)
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in   // two members may share a name
                        HStack {
                            Text(row.name).font(AppFont.bodyBold)
                            Spacer()
                            Text("\(row.points) points").font(AppFont.body).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            } header: {
                Text("Leaderboard").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                if isLeader && !isOn { Text("Off: your group sees no leaderboard.").font(AppFont.body) }
            }
            .task(id: isOn) {
                guard isOn, let key = await SharedChallenges.crewKey() else { return }
                await groups.loadMembers(groupID)
                cards = Dictionary(await Rewards.loadCards(crewKey: key).map { ($0.id, $0.card) }, uniquingKeysWith: { a, _ in a })
            }
        }
    }
}

/// Blueprint 2.1 (C-002): the days the group works. The leader picks them (default all seven); everyone else sees them.
/// REM: Michael 2026-11-26: each group sets its own schedule (Mon/Wed/Fri, every other day; rest days show as rest days),
/// REM: default Monday to Sunday, built on My Week, not from scratch. "Yes to each it's own".
private struct GroupScheduleSection: View {
    let conference: Conference
    let groupID: String
    @ObservedObject private var groups = RepCrewGroups.shared
    @State private var problem: String?

    private var isLeader: Bool { groups.myCrewID != nil && groups.myCrewID == conference.leaderID }
    private var days: Set<Int> { groups.schedule(groupID) }

    var body: some View {
        Section {
            if isLeader {
                ForEach(1...7, id: \.self) { day in
                    Toggle(isOn: Binding(get: { days.contains(day) }, set: { on in
                        var next = days
                        if on { next.insert(day) } else { next.remove(day) }
                        guard !next.isEmpty else { return }   // A group works at least one day.
                        Task {
                            do { try await groups.saveSchedule(groupID, weekdays: next); problem = nil }
                            catch { problem = "Couldn't save the schedule: \(error.localizedDescription)" }
                        }
                    })) {
                        Text(Calendar.current.weekdaySymbols[day - 1]).font(AppFont.bodyBold)
                    }
                }
            } else {
                Text(days.count == 7 ? "Every day" : days.sorted().map { Calendar.current.weekdaySymbols[$0 - 1] }.joined(separator: ", "))
                    .font(AppFont.bodyBold)
            }
            if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            if isLeader {
                // Blueprint 2.3: the leader plans the week from one screen.
                NavigationLink { PlanWeekScreen(conference: conference, groupID: groupID) } label: {
                    Label("Plan the Week", systemImage: "calendar.badge.plus").font(AppFont.bodyBold)
                }
            }
        } header: {
            Text("Workout Days").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            if isLeader { Text("The other days show as rest days on your members' My Week.").font(AppFont.body) }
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
                        var conference = Conference()
                        conference.creator = session.myKey
                        conferences.append(conference)
                    } label: {
                        Label("Add Group", systemImage: "plus.circle.fill").font(AppFont.bodyBold)
                    }
                } header: {
                    Text("Groups, in order").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                } footer: {
                    // REM: his word 2026-11-13: "the everyone rule below the add group is TMI and needs to be revised".
                    Text("Members join a group by asking. The number is how many are in it.")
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
        // REM: his word 2026-11-13: "it only lets me press the red -". Always-on edit mode blocked opening a group to name it,
        // REM: so editing is an Edit button now (like Security Levels).
        .toolbar { EditButtonOnPhone().font(AppFont.body) }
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
                // REM: HIS BUILD 272 SCREENSHOT 2026-11-28 17:4x (via Grok 18:11): the icon field showed the raw code name
                // REM: "person.3.sequence.fill". A person picks the picture, never types a symbol name — Apple's standard
                // REM: Picker with each icon shown, the way Reminders picks a list icon.
                GroupIconPicker(icon: $conference.icon)
            } header: {
                Text("Group").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            }
            ConferenceLookSection(conference: $conference)   // amber 281
            Section {
                RuleField(title: "Who may join (empty = everyone)", rule: $conference.rule)
            } header: {
                Text("Rule").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                Text("Interests and places come from survey answers as flags.").font(AppFont.body)
            }
            // REM: an unreadable rule takes in nobody, same as everywhere else.
            ConferenceInvites(conference: $conference, roster: roster)   // amber 281 part 2
            MemberSection(roster: roster, conference: conference, problem: nil)
        }
    }
}


/// Pick a group's icon by seeing it. The names are what VoiceOver reads; the stored value stays the SF Symbol.
struct GroupIconPicker: View {
    @Binding var icon: String

    static let choices: [(name: String, symbol: String)] = [
        ("Group", "person.3.sequence.fill"), ("Crew", "person.3.fill"), ("Pair", "person.2.fill"),
        ("Running", "figure.run"), ("Walking", "figure.walk"), ("Cycling", "figure.outdoor.cycle"),
        ("Swimming", "figure.pool.swim"), ("Strength", "dumbbell.fill"), ("Yoga", "figure.yoga"),
        ("Boxing", "figure.boxing"), ("Hiking", "figure.hiking"), ("Wheelchair", "figure.roll"),
        ("Heart", "heart.fill"), ("Flame", "flame.fill"), ("Bolt", "bolt.fill"), ("Trophy", "trophy.fill"),
        ("Star", "star.fill"), ("Flag", "flag.fill"), ("Mountain", "mountain.2.fill"), ("Sun", "sun.max.fill"),
        ("Leaf", "leaf.fill"), ("House", "house.fill"),
    ]

    var body: some View {
        Picker(selection: $icon) {
            // REM: a group made before this picker may carry an icon not on the list; it stays and stays selectable.
            if !Self.choices.contains(where: { $0.symbol == icon }), !icon.isEmpty {
                Label("Current", systemImage: icon).tag(icon)
            }
            ForEach(Self.choices, id: \.symbol) { choice in
                Label(choice.name, systemImage: choice.symbol).tag(choice.symbol)
            }
        } label: {
            Text("Icon").font(AppFont.body)
        }
        #if os(iOS)
        .pickerStyle(.navigationLink)
        #endif
        .accessibilityIdentifier("groupIcon")
    }
}
