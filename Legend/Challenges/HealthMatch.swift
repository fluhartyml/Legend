//
//  HealthMatch.swift
//  Legend
//
//  Match Health workouts to your challenge exercises — amber 238 (checklist #28, Rep Crew HealthMatch.swift, b1f6cae).
//
//  REM: his idea for Rep Crew, 2026-10-23: "can they list in two colums colum one is health app data and colum two is crew
//  REM: app data and they match colum a with colum b" — locked the same day ("lock in 022g"), Health READ of workouts approved.
//  REM: "colum a is the data source of truth": Legend counts what Health recorded and never edits, invents or estimates time
//  REM: or calories. How a pairing counts is yours to pick ("if in doubt let the user decide"): Off · Checks off the day ·
//  REM: Minutes · Calories. Legend's own sets (Start Routine, brand "Legend") are left out so nothing counts twice.
//  REM: Built 2026-11-09 at his word ("yes do the icloud lines first"). NOTHING TO DEPLOY: CD_HealthMatch is already in
//  REM: Legend's container's Production schema (CloudKit-Schema.ckdb), and Progress.minutes / .calories already in Rep Crew's.
//  REM: Same class and field names as Rep Crew so the move back carries the pairings.
//  REM: Rep Crew's Menu pickers are Pickers here — his 11-05 rule, no "…" menus.
//  REM: The model is on every platform (one SwiftData schema everywhere); Health itself is iPhone and iPad only.
//
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftData
import SwiftUI
#if os(iOS)
import HealthKit
#endif

// MARK: - The member's choice

/// How matched workouts count toward their exercise.
enum HealthCount: String, CaseIterable, Identifiable {
    case off, checksDay, minutes, calories
    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: "Off"
        case .checksDay: "Checks off the day"
        case .minutes: "Minutes"
        case .calories: "Calories"
        }
    }
}

/// One pairing: Health workouts of one type from one app → one exercise. Kept beside the goal it counts toward, so
/// deleting the challenge deletes its pairings.
@Model
final class HealthMatch {
    /// "<workout type>|<source app's bundle ID>" — the Column A row.
    var workoutKey: String = ""
    var workoutName: String = ""
    var sourceName: String = ""
    var countRaw: String = HealthCount.off.rawValue
    var createdAt: Date = Date.now
    var goal: ExerciseGoal?

    init(workoutKey: String, workoutName: String, sourceName: String, count: HealthCount = .off) {
        self.workoutKey = workoutKey
        self.workoutName = workoutName
        self.sourceName = sourceName
        self.countRaw = count.rawValue
    }

    var count: HealthCount {
        get { HealthCount(rawValue: countRaw) ?? .off }
        set { countRaw = newValue.rawValue }
    }
}

extension Challenge {
    /// Any pairing that counts, so screens don't read Health for people who never matched.
    var countsHealth: Bool { allGoals.contains { $0.allHealthMatches.contains { $0.count != .off } } }
    var healthMinutesToday: Int { allGoals.reduce(0) { $0 + $1.healthMinutes(on: .now) } }
    var healthCaloriesToday: Int { allGoals.reduce(0) { $0 + $1.healthCalories(on: .now) } }
}

/// "Share Health minutes and calories with your crew" — off by default (Rep Crew CrewSettings.shareHealth).
enum HealthShare {
    static let key = "shareHealthWithCrew"
    static var isOn: Bool { UserDefaults.standard.bool(forKey: key) }
}

#if os(iOS)

// MARK: - What Health recorded

/// One workout as Health holds it. Seconds and calories are Health's own numbers, untouched.
struct HealthWorkout {
    let key: String
    let name: String
    let sourceName: String
    let start: Date
    let seconds: Double
    let kilocalories: Double
}

/// A Column A row: every workout of one type from one app.
struct HealthGroup: Identifiable {
    let id: String
    let name: String
    let sourceName: String
    let count: Int
    let last: Date
}

@Observable
final class HealthLibrary {
    static let shared = HealthLibrary()

    private(set) var all: [HealthWorkout] = []
    @ObservationIgnored private var byDay: [Date: [HealthWorkout]] = [:]
    private(set) var hasLoaded = false
    @ObservationIgnored private var lastLoad: Date?

    /// Column A, most recently used first.
    var groups: [HealthGroup] {
        Dictionary(grouping: all, by: \.key).compactMap { key, workouts in
            guard let first = workouts.first else { return nil }
            return HealthGroup(id: key, name: first.name, sourceName: first.sourceName, count: workouts.count,
                               last: workouts.map(\.start).max() ?? first.start)
        }
        .sorted { $0.last > $1.last }
    }

    func workouts(on date: Date) -> [HealthWorkout] { byDay[Calendar.current.startOfDay(for: date)] ?? [] }

    /// Reads the last year of workouts. Health never says whether reading was allowed — a "no" just looks like no
    /// workouts — so an empty list explains where to turn it on.
    @MainActor func refresh(force: Bool = false) async {
        if !force, let lastLoad, Date.now.timeIntervalSince(lastLoad) < 30 { return }
        guard HealthSets.available else { hasLoaded = true; return }
        lastLoad = .now
        let store = HealthSets.store
        do {
            try await store.requestAuthorization(toShare: HealthSets.shareTypes, read: HealthSets.readTypes)
            let since = Calendar.current.date(byAdding: .day, value: -366, to: .now) ?? .distantPast
            let descriptor = HKSampleQueryDescriptor(
                predicates: [.workout(HKQuery.predicateForSamples(withStart: since, end: nil))],
                sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)])
            let found = try await descriptor.result(for: store)
            let energy = HKQuantityType(.activeEnergyBurned)
            let workouts = found.filter { !Self.isLegends($0) }.map { workout in
                HealthWorkout(key: "\(workout.workoutActivityType.rawValue)|\(workout.sourceRevision.source.bundleIdentifier)",
                              name: workout.workoutActivityType.crewName,
                              sourceName: workout.sourceRevision.source.name,
                              start: workout.startDate,
                              seconds: workout.duration,
                              kilocalories: workout.statistics(for: energy)?.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0)
            }
            all = workouts
            byDay = Dictionary(grouping: workouts) { Calendar.current.startOfDay(for: $0.start) }
        } catch {
            // Health said no or isn't set up; leave what was read before.
        }
        hasLoaded = true
    }

    /// Legend's own sets (Start Routine and anything branded Legend) — never counted twice.
    private static func isLegends(_ workout: HKWorkout) -> Bool {
        let mine = Bundle.main.bundleIdentifier ?? "com.legend"
        return workout.sourceRevision.source.bundleIdentifier.hasPrefix(mine)
            || (workout.metadata?[HKMetadataKeyWorkoutBrandName] as? String) == "Legend"
    }
}

// MARK: - How a goal counts them

extension ExerciseGoal {
    private func healthWorkouts(on date: Date, counting: HealthCount) -> [HealthWorkout] {
        let keys = Set(allHealthMatches.filter { $0.count == counting }.map(\.workoutKey))
        guard !keys.isEmpty else { return [] }
        return HealthLibrary.shared.workouts(on: date).filter { keys.contains($0.key) }
    }

    /// A workout paired as "Checks off the day" was recorded on `date`.
    func checkedByHealth(on date: Date) -> Bool { !healthWorkouts(on: date, counting: .checksDay).isEmpty }

    /// Whole minutes Health recorded on `date` for pairings set to Minutes. Shown, never rounded up.
    func healthMinutes(on date: Date) -> Int {
        Int(healthWorkouts(on: date, counting: .minutes).reduce(0) { $0 + $1.seconds } / 60)
    }

    /// Calories Health recorded on `date` for pairings set to Calories. Zero when the app didn't record any.
    func healthCalories(on date: Date) -> Int {
        Int(healthWorkouts(on: date, counting: .calories).reduce(0) { $0 + $1.kilocalories })
    }
}

// MARK: - The matching screen

struct HealthMatchScreen: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Challenge.startDate, order: .reverse) private var challenges: [Challenge]
    @Query(sort: \HealthMatch.createdAt) private var matches: [HealthMatch]
    @State private var library = HealthLibrary.shared
    @AppStorage(HealthShare.key) private var shareHealth = false

    /// Column B: exercises in challenges that haven't finished.
    private var goals: [ExerciseGoal] { challenges.filter { !$0.isFinished }.flatMap(\.sortedGoals) }

    var body: some View {
        List {
            Section {
                Text("Pair a workout from Health with one of your exercises, then pick how it counts. Rep Crew Accountability uses the time and calories Health recorded and never changes them. Your own Rep Crew Accountability sets aren't listed, so nothing counts twice.")
                    .font(AppFont.body)
                Toggle(isOn: $shareHealth) {
                    Text("Share minutes and calories with your crew").font(AppFont.body)
                }
                .accessibilityIdentifier("shareHealth")
                Text(shareHealth ? "Your crew sees today's matched minutes and calories under your name on the board."
                                 : "Off — only you see your Health minutes and calories.")
                    .font(AppFont.body).foregroundStyle(.secondary)
            }

            Section {
                if !library.hasLoaded {
                    HStack { ProgressView(); Text("Reading Health…").font(AppFont.body) }
                } else if library.groups.isEmpty {
                    Text("No workouts from other apps in the last year. If you have some, open Settings, tap Health, then Data Access & Devices, then \(Client.appName), and turn on Workouts and Active Energy under Read.")
                        .font(AppFont.body)
                }
                ForEach(library.groups) { group in
                    MatchRow(group: group, match: matches.first { $0.workoutKey == group.id }, goals: goals,
                             onMatch: { pair(group, with: $0) }, onUnmatch: unmatch)
                }
            } header: {
                HStack {
                    Text("From Health")
                    Spacer()
                    Text("Your exercise")
                }
                .font(AppFont.bodyBold).textCase(nil)
            } footer: {
                Text("Checks off the day: one matched workout completes that exercise for the day. Minutes or Calories: the day's total shows under your exercise, and on the board if you share it; the board still ranks by reps. Off: matched, but not counted.")
                    .font(AppFont.body)
            }

            Section {
                if goals.isEmpty {
                    Text("No running or upcoming challenges yet.").font(AppFont.body)
                }
                ForEach(goals) { goal in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(goal.name).font(AppFont.bodyBold)
                        Text(goal.challenge?.title ?? "").font(AppFont.body).foregroundStyle(.secondary)
                        Text(goal.allHealthMatches.isEmpty
                             ? "No Health workouts matched"
                             : goal.allHealthMatches.map { "\($0.workoutName) from \($0.sourceName): \($0.count.label)" }.joined(separator: "\n"))
                            .font(AppFont.body)
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("Your exercises").font(AppFont.bodyBold).textCase(nil)
            }
        }
        .navigationTitle("Match Health Workouts")
        .navigationBarTitleDisplayMode(.inline)
        .task { await library.refresh(force: true) }
        .refreshable { await library.refresh(force: true) }
    }

    /// One exercise per Column A row; matching it again moves it. A new pairing starts Off — you pick.
    private func pair(_ group: HealthGroup, with goal: ExerciseGoal) {
        if let existing = matches.first(where: { $0.workoutKey == group.id }) {
            existing.goal = goal
        } else {
            let match = HealthMatch(workoutKey: group.id, workoutName: group.name, sourceName: group.sourceName)
            context.insert(match)
            match.goal = goal
        }
        try? context.save()
    }

    private func unmatch(_ match: HealthMatch) {
        context.delete(match)
        try? context.save()
    }
}

/// Column A, the exercise it's paired with, and how it counts.
private struct MatchRow: View {
    let group: HealthGroup
    let match: HealthMatch?
    let goals: [ExerciseGoal]
    let onMatch: (ExerciseGoal) -> Void
    let onUnmatch: (HealthMatch) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name).font(AppFont.bodyBold)
                Text("\(group.sourceName) · \(group.count) \(group.count == 1 ? "workout" : "workouts")")
                    .font(AppFont.body).foregroundStyle(.secondary)
            }
            Picker(selection: Binding<PersistentIdentifier?>(
                get: { match?.goal?.persistentModelID },
                set: { id in
                    if let id, let goal = goals.first(where: { $0.persistentModelID == id }) { onMatch(goal) }
                    else if id == nil, let match { onUnmatch(match) }
                })) {
                Text("Not matched").tag(PersistentIdentifier?.none)
                ForEach(goals) { goal in
                    Text("\(goal.name) · \(goal.challenge?.title ?? "")").tag(Optional(goal.persistentModelID))
                }
            } label: {
                Text("Matched to").font(AppFont.body)
            }
            .font(AppFont.body)
            .accessibilityIdentifier("healthMatchGoal")
            if let match {
                Picker(selection: Binding(get: { match.count }, set: { match.count = $0; try? match.modelContext?.save() })) {
                    ForEach(HealthCount.allCases) { Text($0.label).tag($0) }
                } label: {
                    Text("Counts").font(AppFont.body)
                }
                .font(AppFont.body)
                .accessibilityIdentifier("healthMatchCounts")
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Workout names

extension HKWorkoutActivityType {
    /// Plain names for Column A. Health has no name API; uncommon types fall back to "Other workout".
    var crewName: String {
        switch self {
        case .running: "Running"
        case .walking: "Walking"
        case .hiking: "Hiking"
        case .cycling: "Cycling"
        case .swimming: "Swimming"
        case .rowing: "Rowing"
        case .elliptical: "Elliptical"
        case .stairClimbing: "Stair climbing"
        case .stairs: "Stairs"
        case .yoga: "Yoga"
        case .pilates: "Pilates"
        case .dance: "Dance"
        case .boxing: "Boxing"
        case .kickboxing: "Kickboxing"
        case .martialArts: "Martial arts"
        case .traditionalStrengthTraining: "Strength training"
        case .functionalStrengthTraining: "Functional strength training"
        case .highIntensityIntervalTraining: "Interval training"
        case .crossTraining: "Cross training"
        case .coreTraining: "Core training"
        case .flexibility: "Flexibility"
        case .cooldown: "Cooldown"
        case .mixedCardio: "Mixed cardio"
        case .jumpRope: "Jump rope"
        case .gymnastics: "Gymnastics"
        case .climbing: "Climbing"
        case .tennis: "Tennis"
        case .basketball: "Basketball"
        case .soccer: "Soccer"
        case .golf: "Golf"
        case .wheelchairRunPace: "Wheelchair, run pace"
        case .wheelchairWalkPace: "Wheelchair, walk pace"
        case .handCycling: "Hand cycling"
        default: "Other workout"
        }
    }
}

#else

// The Mac and Apple TV have no Health store: matched workouts count where Health lives.
extension ExerciseGoal {
    func checkedByHealth(on date: Date) -> Bool { false }
    func healthMinutes(on date: Date) -> Int { 0 }
    func healthCalories(on date: Date) -> Int { 0 }
}

#endif
