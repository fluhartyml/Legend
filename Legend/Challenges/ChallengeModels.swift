//
//  ChallengeModels.swift
//  Legend
//
//  A challenge: a title, a start day, how many days, and its exercises, each with a daily target. Reps are logged
//  against an exercise; what's left today is the target minus today's reps.
//
//  REM: amber line 211 (checklist #1, Rep Crew 7d3ca92), settled 2026-11-08: Rep Crew's features merge into Legend,
//  REM: "legend bbs is the tie breaker". Line 192, his word 2026-11-08: "challenges are separate because challenges can
//  REM: be made by any user" — their own menu, not Doors. "challenges dont need a group": a challenge stands alone.
//  REM: WHY these exact class and field names: Legend's container (iCloud.com.sandbox.playground) already carries Rep
//  REM: Crew's SwiftData types in Production — CD_Challenge, CD_ExerciseGoal, CD_RepEntry (CloudKit-Schema.ckdb). Same
//  REM: names and only fields that schema has, so nothing new needs deploying. Rep Crew's RepEntry.note is left out on
//  REM: purpose: CD_note isn't in the schema. Add a field here only together with the schema and his deploy.
//  REM: Kept in the person's own iCloud (the private database), like Rep Crew (his 2026-10-24: "the challenges should
//  REM: be in the cloud … so when one phone is removed they still live on"). If iCloud can't open the store, the same
//  REM: file opens on the device alone, so nothing is lost.
//

import Foundation
import SwiftData

@Model
final class Challenge {
    var title: String = ""
    var startDate: Date = Date.now
    var days: Int = 1
    var createdAt: Date = Date.now
    // Rep Crew's sharing fields, kept so the records match its schema; a solo challenge leaves them empty.
    var crewID: String = ""
    var leaderID: String = ""
    var isPublic: Bool = false
    var restoredFromCrew: Bool = false
    var restoredDay: Int = 0
    var restoredRepsToday: Int = 0
    var weekdays: String = ""

    @Relationship(deleteRule: .cascade, inverse: \ExerciseGoal.challenge)
    var goals: [ExerciseGoal]? = []
    var allGoals: [ExerciseGoal] { goals ?? [] }

    init(title: String, startDate: Date, days: Int) {
        self.title = title
        self.startDate = Calendar.current.startOfDay(for: startDate)
        self.days = max(days, 1)
        self.createdAt = .now
    }

    var sortedGoals: [ExerciseGoal] { allGoals.sorted { $0.order < $1.order } }

    var lastDay: Date { Calendar.current.date(byAdding: .day, value: days - 1, to: startDate) ?? startDate }

    /// Day 1, 2, 3… of the challenge, or nil before it starts or after it ends.
    func dayNumber(on date: Date = .now) -> Int? {
        let day = Calendar.current.startOfDay(for: date)
        guard let offset = Calendar.current.dateComponents([.day], from: startDate, to: day).day,
              offset >= 0, offset < days else { return nil }
        return offset + 1
    }

    var hasStarted: Bool { isArchived || Calendar.current.startOfDay(for: .now) >= startDate }
    /// REM: amber 225: an archived challenge is finished early (ArchiveChallenge.swift).
    var isFinished: Bool { isArchived || Calendar.current.startOfDay(for: .now) > lastDay }
    var isActive: Bool { dayNumber() != nil && !isArchived }

    func isComplete(on date: Date) -> Bool { !allGoals.isEmpty && allGoals.allSatisfy { $0.isMet(on: date) } }

    /// When reps were last logged on any of its exercises.
    var lastLogged: Date? { allGoals.flatMap(\.allEntries).map(\.loggedAt).max() }

    /// REM: amber 219 (Rep Crew 37490da): "Oct 25 – Nov 7 · active 2 hours ago", so new and stale challenges look different.
    var activityLine: String {
        let activity = lastLogged.map { "active \($0.formatted(.relative(presentation: .named)))" } ?? "no reps yet"
        return "\(dateRange) · \(activity)"
    }

    /// Days from the start through today (or the last day) on which every exercise met its goal.
    var completedDays: Int {
        let cal = Calendar.current
        let end = min(cal.startOfDay(for: .now), lastDay)
        guard end >= startDate else { return 0 }
        var count = 0
        var day = startDate
        while day <= end {
            if isComplete(on: day) { count += 1 }
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return count
    }

    /// Today's results as plain text, ready for a message.
    /// REM: amber 213 (checklist #3, Rep Crew b0b7645): Rep Crew's "Send to Crew" text, line for line.
    var todaysResults: String {
        var lines = [title]
        if let day = dayNumber() {
            lines[0] += " — Day \(day) of \(days)"
            for goal in sortedGoals {
                let done = goal.total(on: .now)
                lines.append("\(goal.name): \(goal.unit.amount(done))/\(goal.unit.label(goal.dailyTarget))\(done >= goal.dailyTarget ? " ✅" : "")")
            }
        }
        lines.append("\(completedDays) of \(days) days completed")
        return lines.joined(separator: "\n")
    }

    var dateRange: String {
        let style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        return "\(startDate.formatted(style)) – \(lastDay.formatted(style))"
    }
}

@Model
final class ExerciseGoal {
    var name: String = ""
    var dailyTarget: Int = 0
    var order: Int = 0
    var unitName: String = ""
    var challenge: Challenge?

    @Relationship(deleteRule: .cascade, inverse: \RepEntry.goal)
    var entries: [RepEntry]? = []
    var allEntries: [RepEntry] { entries ?? [] }
    /// REM: amber 238 — Health workouts paired with this exercise (HealthMatch.swift). Rep Crew's own name and rule.
    @Relationship(deleteRule: .cascade, inverse: \HealthMatch.goal)
    var healthMatches: [HealthMatch]? = []
    var allHealthMatches: [HealthMatch] { healthMatches ?? [] }

    init(name: String, dailyTarget: Int, order: Int) {
        self.name = name
        self.dailyTarget = dailyTarget
        self.order = order
    }

    func total(on date: Date) -> Int {
        let cal = Calendar.current
        return allEntries.filter { cal.isDate($0.loggedAt, inSameDayAs: date) }.reduce(0) { $0 + $1.count }
    }

    func remaining(on date: Date) -> Int { max(dailyTarget - total(on: date), 0) }
    /// REM: amber 238 — a workout matched as "Checks off the day" meets the goal too (HealthMatch.swift, Rep Crew Models.swift).
    func isMet(on date: Date) -> Bool { total(on: date) >= dailyTarget || checkedByHealth(on: date) }
}

@Model
final class RepEntry {
    var count: Int = 0
    var loggedAt: Date = Date.now
    var startedAt: Date? = nil
    /// REM: amber 226 — what you didn't eat ("I didn't eat…", FoodLog.swift). Rep Crew's RepEntry.note, same name, so the
    /// REM: move back carries it. Added 2026-11-09 at his word (iCloud lines first). A new field with a default: SwiftData
    /// REM: migrates it by itself; CloudKit adds CD_note in Development, then it is deployed with the rest.
    var note: String = ""
    var goal: ExerciseGoal?

    init(count: Int, loggedAt: Date = .now) {
        self.count = count
        self.loggedAt = loggedAt
    }
}

enum ChallengeStore {
    /// REM: merge blueprint 0.5 (G-001, B-003), 2026-11-27: personal challenges move into Rep Crew's container. His word
    /// REM: 2026-11-08: "keep using rep crews icloud container". The private database belongs to the signed-in person, so
    /// REM: this opens THEIR OWN Rep Crew challenges, never Smitty's. Legend's Challenge, ExerciseGoal, RepEntry and
    /// REM: HealthMatch store the same fields as Rep Crew's (compared 2026-11-27), so no schema change.
    static let containerID = "iCloud.com.accountability.dailyrepcrew"
    /// REM: 0.5 — a NEW local file. The old "Challenges" store still mirrors sandbox.playground and holds the copies
    /// REM: RepCrewCopy made; reusing it would upload those copies into the person's Rep Crew data as duplicates. It is
    /// REM: left on disk untouched, which is also the backup the blueprint asks for before this step.
    static let storeName = "RepCrewChallenges"
    /// The pre-0.5 store (sandbox.playground mirror). Read-only reference; nothing opens it for writing.
    static let oldStoreName = "Challenges"

    /// Opens in the person's private iCloud; falls back to this device alone if iCloud can't open it.
    /// nil when neither opens: the app shows "Couldn't open your challenges" with Try Again (ChallengeStoreGate).
    /// REM: merge blueprint 0.8b (C-009): this was `fatalError("Legend couldn't open its challenges")`, the only hard
    /// crash call in Legend. A store that won't open is now a screen, never a crash.
    @MainActor static private(set) var container: ModelContainer? = open()

    /// Test switch for the 0.8b done check: launch with -ForceChallengeStoreFailure on a Debug build.
    private static var forcedFailure: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-ForceChallengeStoreFailure")
        #else
        return false
        #endif
    }

    private static func open() -> ModelContainer? {
        if forcedFailure { return nil }
        // REM: amber 238 — HealthMatch joins (CD_HealthMatch is already in this container's Production schema).
        let schema = Schema([Challenge.self, ExerciseGoal.self, RepEntry.self, HealthMatch.self])
        let synced = ModelConfiguration(storeName, schema: schema, cloudKitDatabase: .private(containerID))
        if let container = try? ModelContainer(for: schema, configurations: synced) {
            UserDefaults.standard.set(false, forKey: "challengesNotInICloud")
            return container
        }
        UserDefaults.standard.set(true, forKey: "challengesNotInICloud")
        return try? ModelContainer(for: schema, configurations: ModelConfiguration(storeName, schema: schema, cloudKitDatabase: .none))
    }

    /// Try Again: opens the store again if it isn't open. Returns it, or nil if it still won't open.
    @MainActor static func reopen() -> ModelContainer? {
        if container == nil { container = open() }
        return container
    }
}
