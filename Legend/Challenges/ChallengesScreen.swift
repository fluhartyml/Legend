//
//  ChallengesScreen.swift
//  Legend
//
//  Main Menu → Challenges: your challenges, a new one, and each challenge's page where you log reps and see what's left.
//
//  REM: amber line 211 (checklist #1): "Solo daily challenges: create, log reps, what's left." Settled 2026-11-08 by the
//  REM: merge ruling. Line 192, his word 2026-11-08: challenges are their own menu, not Doors, and any user can make one.
//  REM: Line 212: the rep buttons (+5, +10, Other, + daily goal) and undo on the to-go line.
//
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftData
import SwiftUI

struct ChallengesScreen: View {
    @Query(sort: \Challenge.startDate, order: .reverse) private var challenges: [Challenge]
    @State private var creating = false
    @State private var day = Calendar.current.startOfDay(for: .now)
    /// REM: 2026-11-28 shakedown 8.1, his Duo screenshot 09:19: the header showed Fri 11/20 on Sat 11/28 ("i dont know what
    /// REM: happened but i closed and reopened to 11/28"). `day` was set once, when the screen was made, and a screen that
    /// REM: stays alive across midnight kept the old today. Now: if you were on today, you stay on today when the date
    /// REM: changes or the app comes back; a day you picked on purpose is left alone.
    @State private var shownToday = Calendar.current.startOfDay(for: .now)
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var session: Session
    @Environment(\.modelContext) private var context
    @AppStorage("challenges.showActive") private var showActive = true
    /// Redraws the lists when a challenge is archived (amber 225).
    @AppStorage("archivedChallenges") private var archived = ""
    @AppStorage("challenges.showAvailable") private var showAvailable = false
    @AppStorage("challenges.showFinished") private var showFinished = false
    /// REM: amber 214: everyone's public challenges (SharedChallenges.swift), from Rep Crew's iCloud container.
    @State private var listings: [SharedChallenge] = []

    /// Public challenges that aren't yours.
    private var others: [SharedChallenge] {
        let mine = Set(challenges.map(\.crewID).filter { !$0.isEmpty })
        return listings.filter { !mine.contains($0.id) }
    }

    private var active: [Challenge] { challenges.filter(\.isActive) }
    private var upcoming: [Challenge] { challenges.filter { !$0.hasStarted } }
    private var finished: [Challenge] { challenges.filter(\.isFinished) }
    /// Changes whenever a rep is logged or a challenge changes, so the reps-to-go reminders follow (amber 228).
    private var remindersKey: String {
        challenges.map { c in "\(c.title).\(c.isArchived).\(c.allGoals.map { "\($0.dailyTarget)/\($0.total(on: .now))" })" }
            .joined(separator: "|") + ".\(Calendar.current.startOfDay(for: .now).timeIntervalSince1970)"
    }

    /// Keeps the header on today across midnight, unless you had picked another day.
    private func followToday() {
        let now = Calendar.current.startOfDay(for: .now)
        guard now != shownToday else { return }
        if Calendar.current.isDate(day, inSameDayAs: shownToday) { day = now }
        shownToday = now
    }

    var body: some View {
        List {
            #if !os(tvOS)
            Section {
                Button { creating = true } label: {
                    Label("New Challenge", systemImage: "plus.circle.fill")
                        .font(AppFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(ButtonBlue.filled)
                .listRowBackground(Color.clear)
                .accessibilityIdentifier("newChallenge")
            }
            #endif
            // REM: amber 005: the card stack — today's number and the last seven days for each thing you count.
            // REM: amber 007: the day-by-day header above the cards; the cards follow the chosen day.
            if !challenges.isEmpty {
                Section { DayHeader(challenges: challenges, day: $day) }
                Section {
                    // REM: amber 022: the monthly ring, days you completed a challenge.
                    MonthlyRingCard(challenges: challenges, day: day)
                    TrendCards(challenges: challenges, day: day)
                    // REM: amber 021: when you work out, busiest hour starred.
                    HourOfDayCard(challenges: challenges)
                    #if os(iOS)
                    // REM: amber 001.6: Exercise Minutes, Flights Climbed and VO₂ max from Apple Health.
                    HealthCards(day: day)
                    #endif
                }
                Section {
                    // REM: amber 023: the badge grid (Badges.swift).
                    NavigationLink { BadgesScreen() } label: {
                        Label("Badges", systemImage: "rosette").font(AppFont.bodyBold)
                    }
                    // REM: GV-106, his word: "yes fold doors into challenges" — My Week (amber 224) moved here from the Doors Menu.
                    NavigationLink { MyWeekScreen() } label: {
                        Label("My Week", systemImage: "calendar").font(AppFont.bodyBold)
                    }
                    .accessibilityIdentifier("myWeek")
                }
                #if os(iOS)
                if HealthSets.available {
                    Section {
                        // REM: amber 001.6.2 / 025: routes read from Health, no GPS of Legend's own.
                        NavigationLink { HealthWorkoutsScreen() } label: {
                            Label("Your Workouts", systemImage: "map.fill").font(AppFont.bodyBold)
                        }
                        // REM: amber 238 — pair other apps' Health workouts with your exercises (HealthMatch.swift).
                        NavigationLink { HealthMatchScreen() } label: {
                            Label("Match Health Workouts", systemImage: "heart.text.square").font(AppFont.bodyBold)
                        }
                        .accessibilityIdentifier("matchHealth")
                    }
                }
                #endif
            }
            if challenges.isEmpty {
                Section {
                    EmptyLine("No challenges yet. A challenge is a set of exercises with a daily goal, for as many days as you choose.", icon: "figure.strengthtraining.traditional")
                }
            }
            // REM: amber 223 (checklist #13, Rep Crew c39d8ca + 9ce17c9). Smitty's ask, 2026-10-26, his "yes build it": "one
            // REM: thing that says finished challenges active challenges available challenges … then you click on those and it
            // REM: would … just open up the next page" — three drop-downs, remembered on this device: Active open, Available
            // REM: and Finished closed until tapped. Starting Soon rides with Active, as in Rep Crew.
            reveal("Active", count: active.count + upcoming.count, isOpen: $showActive) {
                ForEach(active + upcoming.reversed()) { challenge in
                    NavigationLink { ChallengeDetail(challenge: challenge) } label: { ChallengeRow(challenge: challenge) }
                }
            }
            // REM: amber 214: everyone's public challenges you can ask to join.
            reveal("Available", count: others.count, isOpen: $showAvailable) {
                EveryonesChallenges(listings: others)
            }
            // REM: amber 218 past challenges with Start Again; amber 222's Library link sits here, as in Rep Crew.
            reveal("Finished", count: finished.count, isOpen: $showFinished) {
                ForEach(finished) { challenge in
                    NavigationLink { ChallengeDetail(challenge: challenge) } label: { ChallengeRow(challenge: challenge) }
                }
                NavigationLink { ChallengeLibraryScreen() } label: {
                    Label("Library", systemImage: "books.vertical").font(AppFont.bodyBold)
                }
            }
        }
        .navigationTitle("Challenges")
        .task { await share() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { followToday() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in followToday() }
        // REM: amber 232: your points card follows your challenges (Rewards.swift), as Rep Crew's does on each return.
        .task(id: remindersKey) { await Rewards.sync(challenges, handle: session.me?.handle ?? "", locationVerified: session.me?.zipVerified == true) }
        #if !os(tvOS)
        // REM: amber 228 (Rep Crew df5bcd6): the reps-to-go reminders follow every logged rep (RepReminders.swift).
        .task(id: remindersKey) { await RepReminders.reschedule(challenges) }
        #endif
        .refreshable { await share() }
        // REM: amber 023: a pop-up the moment you earn a badge.
        .modifier(BadgeWatcher(challenges: challenges))
        #if !os(tvOS)
        // REM: his 11-28 word: "you must make challenges in future days" — New Challenge starts on the day you're looking at
        // REM: (today when you're on a past day).
        .sheet(isPresented: $creating) { NewChallenge(start: max(day, Calendar.current.startOfDay(for: .now))) }
        #endif
    }

    /// Your running challenges go to the public space (flagged public or private); then everyone's public ones load.
    private func share() async {
        guard let key = await SharedChallenges.crewKey() else { return }
        let handle = session.me?.handle ?? ""
        // REM: amber 217: challenges this device lost come back from the shared copy.
        await SharedChallenges.restore(context: context, crewKey: key)
        for challenge in challenges where !challenge.isFinished {
            await SharedChallenges.publish(challenge, crewKey: key, handle: handle)
        }
        try? challenges.first?.modelContext?.save()
        await SharedChallenges.subscribeToJoins(crewKey: key)
        // REM: amber 225: challenges you joined that their leader archived.
        await SharedChallenges.pickUpArchives(challenges, crewKey: key)
        // REM: checklist #11: a leader's Edit Exercises reaches your copy of their challenge.
        await SharedChallenges.followLeaders(challenges, crewKey: key)
        listings = await SharedChallenges.publicChallenges(crewKey: key)
    }

    private func reveal<Content: View>(_ title: String, count: Int, isOpen: Binding<Bool>,
                                       @ViewBuilder content: () -> Content) -> some View {
        Section(isExpanded: isOpen) {
            content()
        } header: {
            Button { withAnimation { isOpen.wrappedValue.toggle() } } label: {
                HStack {
                    Text(title).font(AppFont.bodyBold).foregroundStyle(.primary)
                    Spacer()
                    Text("\(count)").font(AppFont.body).foregroundStyle(.secondary)
                    Image(systemName: isOpen.wrappedValue ? "chevron.down" : "chevron.right").font(AppFont.body)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .textCase(nil)
            .accessibilityLabel("\(title), \(count)")
            .accessibilityHint(isOpen.wrappedValue ? "Closes the list" : "Opens the list")
        }
    }
}

private struct ChallengeRow: View {
    let challenge: Challenge

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(challenge.title).font(AppFont.bodyBold)
                Text(detail).font(AppFont.body).foregroundStyle(.secondary)
                Text(challenge.activityLine).font(AppFont.body).foregroundStyle(.secondary)
            }
            Spacer()
            // REM: amber 243: green when today is done, and today's sets (DailyStats.swift).
            if challenge.isActive { DaySeal(challenge: challenge, day: .now) }
        }
        .padding(.vertical, 4)
    }

    private var detail: String {
        if let day = challenge.dayNumber() {
            let done = challenge.isComplete(on: .now) ? " · done today" : ""
            return "Day \(day) of \(challenge.days)\(done)"
        }
        return challenge.hasStarted ? "Finished" : "Starts \(challenge.startDate.formatted(.dateTime.month(.abbreviated).day()))"
    }
}

// MARK: - One challenge

struct ChallengeDetail: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: Session
    let challenge: Challenge
    @State private var confirmDelete = false
    @State private var routine = false
    @State private var editing = false
    @State private var confirmArchive = false
    /// What the last Mark Whole Workout Done tap logged, so Undo takes back exactly that (blueprint 3.1).
    @State private var wholeWorkout: [RepEntry] = []
    /// Blueprint 6.1: the Mixed Timed Workout sheet.
    @State private var mixedWorkout = false
    @AppStorage("crewKey") private var crewKey = ""

    var body: some View {
        List {
            Section {
                Text(status).font(AppFont.body)
                // REM: amber 243: today's sets, amounts and timed minutes (DailyStats.swift).
                if challenge.isActive, let stats = challenge.statsText(on: .now) {
                    Text("Today: \(stats)").font(AppFont.bodyBold)
                }
                // REM: amber 230: who started it, when, and when it closed (ArchiveChallenge.swift).
                ChallengeByline(challenge: challenge)
            }
            // REM: amber 219: Start Routine — each exercise in order, a timed set at a time (Routine.swift).
            if challenge.isActive && !challenge.allGoals.isEmpty && !challenge.isComplete(on: .now) {
                Section {
                    Button { routine = true } label: {
                        Label("Start Routine", systemImage: "play.fill").font(AppFont.bodyBold)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(ButtonBlue.filled)
                    .listRowBackground(Color.clear)
                    // REM: blueprint 6.1 (amber D-006): timed rounds of the same exercises (MixedTimedWorkout.swift).
                    Button { mixedWorkout = true } label: {
                        Label("Mixed Timed Workout", systemImage: "timer").font(AppFont.bodyBold)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .tint(ButtonBlue.text)
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("mixedTimedWorkout")
                    // REM: blueprint 3.1 (amber C-004): one check per exercise stays; this also logs every exercise's
                    // REM: daily goal in one tap. Undo takes back exactly what that tap logged.
                    Button { markWholeWorkoutDone() } label: {
                        Label("Mark Whole Workout Done", systemImage: "checkmark.circle.fill").font(AppFont.bodyBold)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .tint(ButtonBlue.text)
                    .listRowBackground(Color.clear)
                }
            }
            // REM: blueprint 3.2 (amber C-005): after finishing, an optional short comment ("I could have done more") goes to
            // REM: the crew, as a CrewMessage (LegendCrewMessage while testing). Today's Entry note stays on the device.
            if challenge.isComplete(on: .now), let listing = sharedListing, !crewKey.isEmpty, let day = challenge.dayNumber() {
                FinishedCommentSection(crewID: listing.id, day: day, crewKey: crewKey)
            }
            if !wholeWorkout.isEmpty && challenge.isComplete(on: .now) {
                Section {
                    Button { undoWholeWorkout() } label: {
                        Label("Undo Whole Workout", systemImage: "arrow.uturn.backward").font(AppFont.bodyBold)
                    }
                    .tint(ButtonBlue.text)
                }
            }
            #if !os(tvOS)
            // REM: amber 224: Every day, or the weekdays you pick (MyWeek.swift).
            if !challenge.isFinished { MyWeekSection(challenge: challenge) }
            #endif
            // REM: amber 215: requests to join, for the leader to Approve or Decline.
            JoinRequestsSection(challenge: challenge)
            // REM: amber 239: each day's sets with time, length and heart rate (DaySets.swift).
            if challenge.hasStarted {
                Section {
                    NavigationLink { DaysList(challenge: challenge) } label: {
                        Label("Sets by Day", systemImage: "calendar").font(AppFont.bodyBold)
                    }
                }
            }
            ForEach(challenge.sortedGoals) { goal in
                GoalSection(goal: goal, today: challenge.isActive)
            }
            // REM: amber 243: every set as a dot, by date, one color per exercise (DailyStats.swift).
            ActivitySection(challenge: challenge)
            #if !os(tvOS)
            // REM: amber 031: today's note, photo and voice memo (DayEntry.swift).
            if challenge.isActive { DayEntrySection(challenge: challenge) }
            // REM: blueprint 7.2 (Q7): Rep Crew's photo strip — everyone in the challenge sees it (PhotoBoard.swift).
            if !challenge.crewID.isEmpty && !crewKey.isEmpty {
                PhotoBoardSection(crewID: challenge.crewID, leaderID: challenge.leaderID.isEmpty ? crewKey : challenge.leaderID,
                                  title: challenge.title, canAdd: !challenge.isFinished)
            }
            #endif
            #if !os(tvOS)
            if challenge.isFinished {
                Section {
                    Button { startAgain() } label: {
                        Label("Start Again", systemImage: "arrow.clockwise").font(AppFont.bodyBold)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(ButtonBlue.filled)
                    .listRowBackground(Color.clear)
                } footer: {
                    Text("A new \(challenge.days)-day challenge with the same exercises and goals, starting today.")
                        .font(AppFont.body)
                }
            }
            // REM: amber 213: Rep Crew keeps Delete in a "···" menu; his rule no_overflow_menus_unless_unavoidable (11-05)
            // REM: wins, so both are their own buttons. "Send to Crew" is Rep Crew's word; Legend's words win in the merge.
            Section {
                // REM: amber 221: units and daily goals on a running challenge (EditExercises.swift).
                // REM: checklist #11 (Rep Crew e5dcea4), his "yes build both in legend" 2026-11-27 21:3x: leader only, as in
                // REM: Rep Crew — the shared record is the leader's, and members' copies follow it (SharedChallenges.followLeaders).
                if !challenge.isFinished, challenge.leaderID.isEmpty || challenge.leaderID == crewKey {
                    Button { editing = true } label: {
                        Label("Edit Exercises", systemImage: "slider.horizontal.3").font(AppFont.bodyBold)
                    }
                    .tint(ButtonBlue.text)
                }
                if challenge.isPublic, !challenge.crewID.isEmpty, let shared = sharedListing {
                    NavigationLink { SharedBoardScreen(challenge: shared, showsJoin: false) } label: {
                        Label("Today's Board", systemImage: "list.number").font(AppFont.bodyBold)
                    }
                }
                // REM: amber 216 (Rep Crew bb2e19f, ccb713c): one share, progress first, then how to join (his Rep Crew
                // REM: word 10-22: "its a duplicate share sheet" — so one button, not two).
                ShareLink(item: shareText) {
                    Label(joinable ? "Share Challenge" : "Share Today's Results", systemImage: "square.and.arrow.up")
                        .font(AppFont.bodyBold)
                }
                .tint(ButtonBlue.text)
                #if os(iOS)
                // REM: amber 257: invite one person from your contacts, not all of them (ContactCards.swift).
                Button { InvitePresenter.shared.invite(text: shareText, subject: "Join me on \(challenge.title)") } label: {
                    Label("Invite One Person", systemImage: "person.badge.plus").font(AppFont.bodyBold)
                }
                .tint(ButtonBlue.text)
                .accessibilityIdentifier("inviteOne")
                #endif
                // REM: amber 225: the leader archives it for everyone (ArchiveChallenge.swift).
                if !challenge.isFinished && (challenge.leaderID.isEmpty || challenge.leaderID == crewKey) {
                    Button { confirmArchive = true } label: {
                        Label("Archive Challenge", systemImage: "archivebox.fill").font(AppFont.bodyBold)
                    }
                    .tint(ButtonBlue.text)
                }
                Button("Delete Challenge", role: .destructive) { confirmDelete = true }
                    .font(AppFont.body)
            }
            #endif
        }
        .navigationTitle(challenge.title)
        // REM: amber 214: today's total goes to the challenge's board whenever it changes.
        #if os(iOS)
        // REM: amber 238 — read Health when a pairing counts, so the day's minutes, calories and check-offs show.
        .task { if challenge.countsHealth { await HealthLibrary.shared.refresh() } }
        #endif
        .task(id: progressKey) {
            guard challenge.isActive, let key = await SharedChallenges.crewKey() else { return }
            await SharedChallenges.postProgress(challenge, crewKey: key, handle: session.me?.handle ?? "")
        }
        .sheet(isPresented: $routine) { RoutineView(challenge: challenge) }
        .sheet(isPresented: $mixedWorkout) { MixedTimedWorkoutView(challenge: challenge) }   // Blueprint 6.1
        #if !os(tvOS)
        .sheet(isPresented: $editing) { EditExercises(challenge: challenge) }
        #endif
        .confirmationDialog("Archive \(challenge.title)?", isPresented: $confirmArchive, titleVisibility: .visible) {
            Button("Start Again from It") { startAgain() }
            Button("Archive for Everyone", role: .destructive) {
                Task {
                    let key = await SharedChallenges.crewKey() ?? ""
                    await SharedChallenges.archive(challenge, crewKey: key, handle: session.me?.handle ?? "")
                    dismiss()
                }
            }
        } message: {
            Text("It moves to Finished for everyone on it. You can always start a new one from it.").font(AppFont.body)
        }
        .confirmationDialog("Delete \(challenge.title)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                // REM: amber 214: a deleted challenge leaves everyone's list too.
                // REM: amber 217: leaving one you joined removes your Membership, so it isn't rebuilt.
                let crewID = challenge.crewID, leader = challenge.leaderID
                Task {
                    guard let key = await SharedChallenges.crewKey() else { return }
                    if leader == key { await SharedChallenges.unpublish(crewID: crewID) }
                    else { await SharedChallenges.leave(crewID: crewID, crewKey: key) }
                }
                context.delete(challenge)
                try? context.save()
                dismiss()
            }
        } message: {
            Text("Its reps go with it, on every device signed in to your iCloud.").font(AppFont.body)
        }
    }

    /// REM: amber 218: a fresh copy starting today; the finished one stays in Past Challenges with its reps.
    private func startAgain() {
        let copy = Challenge(title: challenge.title, startDate: .now, days: challenge.days)
        copy.weekdays = challenge.weekdays
        context.insert(copy)
        for old in challenge.sortedGoals {
            let goal = ExerciseGoal(name: old.name, dailyTarget: old.dailyTarget, order: old.order)
            goal.unitName = old.unitName
            goal.challenge = copy
            context.insert(goal)
        }
        try? context.save()
        dismiss()
    }

    /// A public challenge others can find and ask to join.
    private var joinable: Bool { challenge.isPublic && !challenge.crewID.isEmpty && !challenge.isFinished }

    /// Today's results, then how to join when it's public.
    /// REM: amber 216, Claude's call 2026-11-08 (no Legend public TestFlight link exists): the install link is Rep Crew's
    /// REM: public TestFlight link. Shared challenges live in Rep Crew's iCloud container (his word 21:1x), so they show
    /// REM: in Rep Crew's Other challenges with Ask to Join as well as in Legend, and everything goes back to Rep Crew.
    private var shareText: String {
        guard joinable else { return challenge.todaysResults }
        return challenge.todaysResults + "\n\nJoin me:\n1. Install Rep Crew with TestFlight: \(SharedChallenges.installLink)\n"
            + "2. Open it, find \(challenge.title) in the challenges list, and tap Ask to Join."
    }

    private func markWholeWorkoutDone() {
        var logged: [RepEntry] = []
        for goal in challenge.sortedGoals {
            let left = goal.remaining(on: .now)
            guard left > 0 else { continue }
            let entry = RepEntry(count: left)
            entry.goal = goal
            context.insert(entry)
            logged.append(entry)
        }
        try? context.save()
        wholeWorkout = logged
    }

    private func undoWholeWorkout() {
        for entry in wholeWorkout { context.delete(entry) }
        try? context.save()
        wholeWorkout = []
    }

    /// This challenge as everyone sees it, for its board.
    private var sharedListing: SharedChallenge? { challenge.sharedListing }

    private var progressKey: String {
        "\(challenge.allGoals.reduce(0) { $0 + $1.total(on: .now) }).\(challenge.isComplete(on: .now)).\(challenge.healthMinutesToday).\(challenge.healthCaloriesToday)"
    }

    private var status: String {
        if let day = challenge.dayNumber() {
            return challenge.isComplete(on: .now) ? "Day \(day) of \(challenge.days). Today is done." : "Day \(day) of \(challenge.days). \(challenge.dateRange)."
        }
        return challenge.hasStarted ? "Finished. \(challenge.dateRange)." : "Starts \(challenge.startDate.formatted(date: .complete, time: .omitted))."
    }
}

/// Blueprint 3.2: one optional comment per challenge day, after the day is done.
private struct FinishedCommentSection: View {
    @EnvironmentObject private var session: Session
    let crewID: String
    let day: Int
    let crewKey: String
    @State private var text = ""
    @State private var sending = false
    @State private var problem: String?
    @AppStorage private var sent: Bool

    init(crewID: String, day: Int, crewKey: String) {
        self.crewID = crewID
        self.day = day
        self.crewKey = crewKey
        _sent = AppStorage(wrappedValue: false, "legend-finished-comment.\(crewID).\(day)")
    }

    var body: some View {
        Section {
            if sent {
                Label("Your comment went to the crew.", systemImage: "checkmark.bubble.fill").font(AppFont.body)
            } else {
                TextField("How did it go? (optional)", text: $text, axis: .vertical).font(AppFont.body).lineLimit(1...4)
                Button {
                    sending = true
                    Task {
                        defer { sending = false }
                        let ok = await SharedChallenges.sendMessage(text.trimmingCharacters(in: .whitespacesAndNewlines), crewID: crewID,
                                                                    kind: .message, senderName: session.me?.handle ?? "A member", crewKey: crewKey)
                        if ok { sent = true; problem = nil } else { problem = "Couldn't send it. Check your connection and try again." }
                    }
                } label: {
                    Label("Send to the Crew", systemImage: "paperplane.fill").font(AppFont.bodyBold)
                }
                .disabled(sending || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            }
        } header: {
            Text("Done for Today").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
    }
}

private struct GoalSection: View {
    @Environment(\.modelContext) private var context
    let goal: ExerciseGoal
    let today: Bool
    @State private var typing = false
    @State private var typed = ""
    /// REM: amber 226 — the "I didn't eat…" box (FoodLog.swift).
    @State private var loggingFood = false

    var body: some View {
        let done = goal.total(on: .now)
        let left = goal.remaining(on: .now)
        let minutes = goal.healthMinutes(on: .now)
        let calories = goal.healthCalories(on: .now)
        let byHealth = left > 0 && goal.checkedByHealth(on: .now)
        Section {
            VStack(alignment: .leading, spacing: 12) {
                // REM: amber 238 (Rep Crew ChallengeDetailView): what Health counted today.
                if byHealth {
                    Label("Checked off by a Health workout today.", systemImage: "heart.fill")
                        .font(AppFont.bodyBold).foregroundStyle(.green)
                }
                if minutes > 0 || calories > 0 {
                    Text("From Health today: " + [minutes > 0 ? "\(minutes) min" : nil, calories > 0 ? "\(calories) cal" : nil]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(AppFont.body).foregroundStyle(.secondary)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text("Today").font(AppFont.body)
                    Spacer()
                    Text("\(goal.unit.amount(done)) / \(goal.unit.amount(goal.dailyTarget))").font(AppFont.title).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
                ProgressView(value: Double(min(done, goal.dailyTarget)), total: Double(max(goal.dailyTarget, 1)))
                    .tint(left == 0 ? .green : .accentColor)
                // REM: Undo sits on the "to go" line so the add buttons get the full width (Rep Crew b9e6411).
                HStack {
                    Text(left == 0 ? "Done for today." : "\(goal.unit.label(left)) to go.")
                        .font(AppFont.bodyBold)
                        .foregroundStyle(left == 0 ? Color.green : Color.primary)
                    Spacer()
                    if today {
                        Button { undo() } label: {
                            Image(systemName: "arrow.uturn.backward").font(AppFont.bodyBold)
                        }
                        .buttonStyle(.bordered)
                        .tint(ButtonBlue.text)
                        .disabled(lastToday == nil)
                        .accessibilityLabel("Undo last entry")
                    }
                }
                if today && goal.unit.logsFood {
                    // REM: amber 226 (Rep Crew ChallengeDetailView): one button opens the box; today's list below it.
                    Button { loggingFood = true } label: {
                        Label("I Didn't Eat…", systemImage: "fork.knife").font(AppFont.bodyBold)
                    }
                    .buttonStyle(.bordered)
                    .tint(ButtonBlue.text)
                    .accessibilityIdentifier("iDidntEat")
                    FoodTodayList(goal: goal)
                } else if today {
                    // REM: amber 212 (checklist #2, Rep Crew b9e6411): +5, +10, Other, then the whole daily goal in one
                    // REM: tap — his layout in Rep Crew. A goal of 5 or 10 isn't shown twice.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { addButtons }
                        VStack(alignment: .leading, spacing: 10) { addButtons }
                    }
                    #if os(iOS)
                    // REM: amber 227 (Rep Crew 631f1cd): a water exercise brings in today's water from Health.
                    if goal.unit == .ounces && HealthSets.available { WaterFromHealthButton(goal: goal) }
                    #endif
                    if typing {
                        HStack(spacing: 12) {
                            TextField(goal.unit.title, text: $typed)
                                .font(AppFont.body)
                                #if os(iOS)
                                .keyboardType(goal.unit.takesDecimal ? .decimalPad : .numberPad)
                                #endif
                                .accessibilityLabel("Reps for \(goal.name)")
                                .onSubmit { logTyped() }
                            Button("Log") { logTyped() }
                                .font(AppFont.bodyBold)
                                .buttonStyle(.bordered)
                                .tint(ButtonBlue.text)
                                .disabled(typedCount == nil)
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text(goal.name).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
        .sheet(isPresented: $loggingFood) {
            FoodLogSheet(unit: goal.unit) { count, food in goal.logFood(count: count, food: food, in: context) }
        }
    }

    @ViewBuilder private var addButtons: some View {
        ForEach(goal.unit.quickAdds, id: \.self) { addButton($0) }
        Button("Other") { typing.toggle() }
            .font(AppFont.bodyBold)
            .buttonStyle(.bordered)
            .tint(ButtonBlue.text)
            .lineLimit(1)
            .fixedSize()
            .accessibilityLabel("Other amount")
        if !goal.unit.quickAdds.contains(goal.dailyTarget) { addButton(goal.dailyTarget) }
    }

    private func addButton(_ amount: Int) -> some View {
        Button("+\(goal.unit.amount(amount))") { log(amount) }
            .font(AppFont.bodyBold)
            .buttonStyle(.bordered)
            .tint(ButtonBlue.text)
            .lineLimit(1)
            .fixedSize()
            .accessibilityLabel("Add \(goal.unit.label(amount))")
    }

    private var lastToday: RepEntry? {
        goal.allEntries.filter { Calendar.current.isDateInToday($0.loggedAt) }.max { $0.loggedAt < $1.loggedAt }
    }

    private var typedCount: Int? { goal.unit.count(from: typed) }

    private func logTyped() {
        guard let n = typedCount else { return }
        log(n)
        typed = ""
        typing = false
    }

    private func log(_ count: Int) {
        let entry = RepEntry(count: count)
        entry.goal = goal
        context.insert(entry)
        try? context.save()
    }

    private func undo() {
        if let last = lastToday { context.delete(last); try? context.save() }
    }
}

// MARK: - New challenge

// REM: not on Apple TV: no date picker or stepper there, and the TV shows challenges made on your other devices
// REM: (same iCloud), where you can still log reps.
#if !os(tvOS)
struct NewChallenge: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var start = Date.now

    init(start: Date = .now) {
        _start = State(initialValue: start)
    }
    @State private var days = 30
    @State private var exercises: [Draft] = [Draft()]
    /// REM: amber 214 (Rep Crew b1ae23c): public by default, as in Rep Crew.
    @State private var isPublic = true

    struct Draft: Identifiable {
        let id = UUID()
        var name = ""
        var unit = ExerciseUnit.reps
        var target = ExerciseUnit.reps.startingTarget
    }

    private var ready: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty
            && exercises.contains { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $title).font(AppFont.body)
                } header: { header("Name") }
                Section {
                    DatePicker("Starts", selection: $start, displayedComponents: .date).font(AppFont.body)
                    Stepper(value: $days, in: 1...365) { Text("\(days) days").font(AppFont.body) }
                } header: { header("When") }
                Section {
                    Toggle(isOn: $isPublic) { Text("Public").font(AppFont.body) }
                } header: { header("Who can see it") } footer: {
                    Text(isPublic ? "Everyone in the crew sees this challenge and its leaderboard of today's reps."
                                  : "Only you see this challenge.")
                        .font(AppFont.body)
                }
                ForEach($exercises) { $draft in
                    Section {
                        TextField("Exercise, like Push-ups", text: $draft.name).font(AppFont.body)
                        // REM: amber 003 / 030: one-tap icon groups from the kinds you picked (ExerciseKinds.swift).
                        if draft.name.trimmingCharacters(in: .whitespaces).isEmpty {
                            ExerciseGroupsPicker { name, unit in
                                draft.name = name
                                draft.unit = unit
                                draft.target = unit.startingTarget
                            }
                        }
                        // REM: amber 220: what it counts. Changing it resets the goal to that unit's starting goal.
                        Picker(selection: $draft.unit) {
                            ForEach(ExerciseUnit.allCases) { Text($0.title).font(AppFont.body).tag($0) }
                        } label: { Text("Counts").font(AppFont.body) }
                        .onChange(of: draft.unit) { _, unit in draft.target = unit.startingTarget }
                        Stepper(value: $draft.target, in: draft.unit.targetRange, step: draft.unit.targetStep(at: draft.target)) {
                            Text("\(draft.unit.label(draft.target)) a day").font(AppFont.body)
                        }
                        if exercises.count > 1 {
                            Button("Remove Exercise", role: .destructive) { exercises.removeAll { $0.id == draft.id } }
                                .font(AppFont.body)
                        }
                    } header: { header("Exercise") }
                }
                Section {
                    Button { exercises.append(Draft()) } label: {
                        Label("Add Exercise", systemImage: "plus").font(AppFont.bodyBold)
                    }
                    // REM: amber 226 (Rep Crew 423a539): Smitty's "I didn't eat…" challenge (his word 2026-11-01). Finish
                    // REM: the sentence; add as many as you like. Counts skips; switch Counts to Calories for the calorie race.
                    Button {
                        var draft = Draft()
                        draft.name = "I didn't eat "
                        draft.unit = .skips
                        draft.target = 1
                        if exercises.count == 1, exercises[0].name.trimmingCharacters(in: .whitespaces).isEmpty {
                            exercises[0] = draft
                        } else {
                            exercises.append(draft)
                        }
                    } label: {
                        Label("I Didn't Eat…", systemImage: "fork.knife").font(AppFont.bodyBold)
                    }
                    // REM: amber 227 (Rep Crew 631f1cd): Smitty's water challenge (his word 2026-11-01). Counts in ounces,
                    // REM: 64 a day to start (eight 8-ounce glasses); From Health brings in today's water.
                    Button {
                        var draft = Draft()
                        draft.name = "Water"
                        draft.unit = .ounces
                        draft.target = ExerciseUnit.ounces.startingTarget
                        if exercises.count == 1, exercises[0].name.trimmingCharacters(in: .whitespaces).isEmpty {
                            exercises[0] = draft
                        } else {
                            exercises.append(draft)
                        }
                    } label: {
                        Label("Water", systemImage: "drop.fill").font(AppFont.bodyBold)
                    }
                }
            }
            .navigationTitle("New Challenge")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.font(AppFont.body) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.font(AppFont.bodyBold).disabled(!ready)
                }
            }
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
    }

    private func save() {
        let challenge = Challenge(title: title.trimmingCharacters(in: .whitespaces), startDate: start, days: days)
        challenge.isPublic = isPublic
        context.insert(challenge)
        for (order, draft) in exercises.enumerated() {
            let name = draft.name.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            let goal = ExerciseGoal(name: name, dailyTarget: draft.target, order: order)
            goal.unit = draft.unit
            goal.challenge = challenge
            context.insert(goal)
        }
        try? context.save()
        dismiss()
    }
}
#endif
