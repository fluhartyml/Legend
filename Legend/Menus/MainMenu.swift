//
//  MainMenu.swift
//  Legend
//
//  The Home tab: the menus that aren't a tab of their own. It only jumps to them (Renegade's -^ "go to menu").
//  Inbox, Lobby, Leaderboards and your profile live in their tabs now, so they're not repeated here.
//  REM: his TestFlight note, 2026-10-30 07:14: "map out a bbs structure so commands arnt listed in multiple
//  areas. Commands are menu commands." · his word: "model the app around the Renegade menu system".
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftData
import SwiftUI

struct MainMenu: View {
    @EnvironmentObject private var session: Session
    /// False on big screens: the feeds sit in their own column beside the menu (HomeRoot, RootTabs.swift).
    var feedsBelow = true
    @State private var creating = false
    @State private var applying = false
    @Query(sort: \Challenge.startDate, order: .reverse) private var challenges: [Challenge]
    private var activeChallenges: [Challenge] { challenges.filter(\.isActive) }
    /// What this level means for you, and how to go up.
    private var welcomeLine: String {
        if session.isSysop { return "This is your crew. Coach Mode has every setting." }
        if !session.isValidated {
            // REM: A-118: verifying your email is a step up too (12), next to the ZIP from your location (13).
            var steps: [String] = []
            if !session.emailVerified { steps.append("verify your email (Profile → Settings)") }
            if session.me?.zipVerified != true { steps.append("set your ZIP code from your location (Profile → ZIP Code)") }
            let up = steps.isEmpty ? "" : steps.joined(separator: " and ").prefix(1).uppercased()
                + steps.joined(separator: " and ").dropFirst() + " to go up a level. "
            return "You're in. " + up + "When the head coach validates you, you become a Member."
        }
        switch session.level {
        case ..<16: return "You're verified. Post, join challenges and say hello in the feed below. Members get more of the crew."
        case 16..<50: return "Welcome, Member. The whole crew is open to you: challenges, groups, events and messages."
        case 50..<55: return "You can read and write in the message bases."
        case 55..<250: return "You help keep the crew friendly: you can take down pictures and one-liners that break the rules."
        default: return "You help run the crew with the head coach."
        }
    }

    private var myConferences: [Conference] { session.allGroups.filter { session.isIn($0) } }

    /// "Push-ups: 20 to go · Squats: done".
    private func todayLine(_ challenge: Challenge) -> String {
        challenge.sortedGoals.map { goal in
            let left = goal.remaining(on: .now)
            return "\(goal.name): " + (left == 0 ? "done" : "\(goal.unit.label(left)) to go")
        }.joined(separator: " · ")
    }

    var body: some View {
        // REM: the rows (and their order, names, icons and rules) come from the Menu Editor; see MenuSystem.swift.
        // REM: amber 288 (Rep Crew f83e6d2), his Rep Crew word 2026-10-26: "crew member should say 'My Memberships' because
        // REM: it is plural you have more than one challenge". Home's menu rows are what you belong to, so they carry it.
        ConfiguredMenu(menu: .home, firstHeading: "My Memberships") {
            ViewingAsBar()   // amber 270: only while the Sysop is viewing as another level
            // REM: amber 002 / 002.1, his word 2026-11-06: "yes for both apps" — the app greets you by name (Daylio,
            // REM: IMG_0787–0788). From Rep Crew build 226 ("Hello, name" on Home). Legend already asks your handle at
            // REM: sign-up and lets you change it in Settings, so it never asks again. No handle, no greeting.
            if let name = session.me?.handle.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                Section {
                    Text("Hello, \(name)").font(AppFont.heading)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("greeting")
                    // REM: RepCrewCopy.swift, his yes 2026-11-13 19:3x: once your Rep Crew challenges are copied in, Home says so.
                    if session.repCrewArrived {
                        Text("Your challenges and reps from the Rep Crew app are here.").font(AppFont.body)
                            .accessibilityIdentifier("repCrewArrived")
                    }
                }
            }
            // REM: blueprint 2.2 (C-002): "Members see the day's plan on the matching My Week sheet and on Home." Beside
            // REM: your own challenges, never replacing them. Only groups whose leader posted a plan for today.
            let todaysPlans = myConferences.compactMap { group -> (Conference, RepCrewGroups.DayPlan)? in
                guard let id = group.repCrewGroupID, let plan = RepCrewGroups.shared.plan(id, on: .now) else { return nil }
                return (group, plan)
            }
            if !todaysPlans.isEmpty {
                Section {
                    ForEach(todaysPlans, id: \.0.id) { group, plan in
                        NavigationLink { ConferenceScreen(conference: group) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(plan.title.isEmpty ? group.name : "\(group.name): \(plan.title)").font(AppFont.bodyBold)
                                if !plan.exercises.isEmpty { Text(plan.exercises).font(AppFont.body).foregroundStyle(.secondary) }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                } header: {
                    Text("Today's Group Workouts").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                }
            }
            // REM: amber 172, his word Oct 29 (Rep Crew): "promote your challenges" — your running challenges first, above
            // REM: the menu, each with what's left today. Tap one to log reps.
            // REM: amber 177 (Rep Crew Home #6): "Join Your First Challenge" when you have none running.
            if activeChallenges.isEmpty {
                Section {
                    // REM: his 11-28 word: "one or less button taps to get to your final destination two needs pre aproval" —
                    // REM: "Start a New Challenge" opens the New Challenge form itself, not the Challenges screen.
                    if challenges.isEmpty {
                        NavigationLink { ChallengesScreen() } label: {
                            MenuRow(title: "Join Your First Challenge", icon: "figure.strengthtraining.traditional")
                        }
                        .accessibilityIdentifier("firstChallenge")
                    } else {
                        Button { creating = true } label: {
                            MenuRow(title: "Start a New Challenge", icon: "figure.strengthtraining.traditional")
                        }
                        .foregroundStyle(.primary)
                        .accessibilityIdentifier("firstChallenge")
                    }
                }
            }
            if !activeChallenges.isEmpty {
                Section {
                    ForEach(activeChallenges) { challenge in
                        NavigationLink { ChallengeDetail(challenge: challenge) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(challenge.title).font(AppFont.bodyBold)
                                Text(challenge.isComplete(on: .now) ? "Done for today." : todayLine(challenge))
                                    .font(AppFont.body).foregroundStyle(challenge.isComplete(on: .now) ? Color.green : Color.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Your Challenges").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                }
            }
            // REM: amber 288: the challenges you lead, with who has logged today (CrewLeaderSection.swift).
            CrewLeaderSection(challenges: activeChallenges)
            #if os(iOS)
            // REM: amber 174 (Rep Crew Home #3): Log Weight, saved to Health (LogWeight.swift).
            if HealthSets.available {
                Section {
                    NavigationLink { LogWeightScreen() } label: { LogWeightRow() }   // amber 241: latest weight on the row
                }
            }
            #endif
            // REM: amber 173 (Rep Crew Home #2 "Your groups": one card per group, swipe between them, or "You're not in a group
            // REM: yet", then Find a Group and New Group). Groups are Conferences in Legend (his word 2026-11-08).
            Section {
                if myConferences.isEmpty {
                    EmptyLine("You're not in a group yet.", icon: "person.3")
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(myConferences) { conference in
                                NavigationLink { ConferenceScreen(conference: conference) } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Image(systemName: conference.icon).font(AppFont.heading).foregroundStyle(.tint)
                                        Text(conference.name).font(AppFont.bodyBold).lineLimit(2)
                                        if !conference.about.isEmpty {
                                            Text(conference.about).font(AppFont.body).foregroundStyle(.secondary).lineLimit(2)
                                        }
                                    }
                                    .padding(14)
                                    .frame(width: 220, height: 150, alignment: .topLeading)
                                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                NavigationLink { ConferencesScreen() } label: { MenuRow(title: "Find a Group", icon: "magnifyingglass") }
                if session.isSysop {
                    NavigationLink { ConferenceEditor() } label: { MenuRow(title: "New Group", icon: "plus.circle.fill") }
                }
            } header: {
                Text("Your Groups").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            }
            // REM: amber 175 (Rep Crew Home #4 "Welcome card for your level"): every level gets one, not only new users.
            // REM: The level's name comes from the Sysop's Security Levels; the words for new users are unchanged.
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Label(session.isSysop ? "Head Coach" : (session.table.band(for: session.level)?.name ?? "Level \(session.level)"),
                          systemImage: "rosette").font(AppFont.bodyBold)
                    Text(welcomeLine).font(AppFont.body).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("welcomeCard")
                // REM: amber 247: until the Sysop validates you, your application opens again from here, filled in.
                if !session.isSysop && !session.isValidated && session.me != nil {
                    Button { applying = true } label: {
                        MenuRow(title: "Your Application", icon: "doc.text.fill")
                    }
                    .accessibilityIdentifier("yourApplication")
                }
            }
            .sheet(isPresented: $applying) { YourApplication() }
            // REM: his "end should always leave the door open to come back later" (2026-11-01): a survey left with
            // End / Come back later waits here until it's finished.
            if session.me?.surveyLeftAt != nil {
                Section {
                    NavigationLink { FinishSurveyScreen() } label: {
                        MenuRow(title: "Finish the New Crew Member Survey", icon: "list.bullet.clipboard.fill")
                    }
                }
            }
        } bottom: {
            // REM: his hybrid 11-15: Home's lower frame is the feeds — Public and Following (FeedTab.swift).
            // REM: On big screens they move to the column beside the menu instead (HomeRoot, his 11-18 word).
            if feedsBelow { HomeFeeds() }
        }
        .refreshable {
            try? await session.refreshAccess()
            await session.loadFriends()   // the feeds' follow lists (the Feed tab refreshed these)
        }
        // REM: amber 171 (Rep Crew's top bar: ⓘ About, ⚙ Settings, Leaderboards, + New challenge). Legend already shows the
        // REM: board name as the parent title on every screen and has Leaderboard as a tab, so the bar adds About,
        // REM: Settings and + New Challenge on Home. Each is its own button (no "…" menu, his rule 11-05).
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink { AboutLegend() } label: { Label("About", systemImage: "info.circle") }
            }
            ToolbarItem(placement: .primaryAction) {
                NavigationLink { CallerSettings() } label: { Label("Settings", systemImage: "gearshape") }
            }
            #if !os(tvOS)
            ToolbarItem(placement: .primaryAction) {
                Button { creating = true } label: { Label("New Challenge", systemImage: "plus") }
            }
            #endif
        }
        #if !os(tvOS)
        .sheet(isPresented: $creating) { NewChallenge() }
        #endif
    }
}

/// A new user survey left with End / Come back later, picked up at the question where it stopped.
struct FinishSurveyScreen: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var systemName = SystemName.shared
    @State private var survey: Survey?
    @State private var sending = false
    @State private var problem: String?

    var body: some View {
        Group {
            if let problem {
                MenuFrame(page: "New Crew Member Survey") {
                    Section { Text(problem).font(AppFont.body).foregroundStyle(.red) }
                }
            } else if let survey, !survey.isEmpty {
                SurveyRunner(survey: survey, startAt: session.me?.surveyLeftAt) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(systemName.name).font(AppFont.title)
                        BuildLine()
                        Text("New Crew Member Survey").font(AppFont.heading).foregroundStyle(.secondary)
                    }
                } onFinish: { result in
                    Task { await send(result) }
                }
                .overlay { if sending { ProgressView() } }
            } else if survey != nil {
                MenuFrame(page: "New Crew Member Survey") {
                    Section { Text("The head coach isn't using this survey anymore.").font(AppFont.body) }
                }
            } else {
                ProgressView()
            }
        }
        .task {
            do {
                let loaded = try await session.newUserSurvey()
                survey = loaded
                // REM: the Sysop took the survey down, so there's nothing to come back to: the Home row goes away.
                if loaded.isEmpty { try await session.finishSurvey(SurveyResult()) }
            } catch {
                problem = Board.explain(error)
            }
        }
    }

    private func send(_ result: SurveyResult) async {
        sending = true
        do {
            try await session.finishSurvey(result)
            dismiss()
        } catch {
            problem = Board.explain(error)
        }
        sending = false
    }
}
