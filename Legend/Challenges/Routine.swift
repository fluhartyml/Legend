//
//  Routine.swift
//  Legend
//
//  Start Routine: the challenge's exercises one after another, each a timed set that asks how many were done.
//
//  REM: amber 219 (checklist #9, Rep Crew 37490da), settled 2026-11-08 by the merge ruling. His word in Rep Crew,
//  REM: 2026-10-25: "1 set of situps 1 set of pushups 1 set of pullups each set would have the exercise timer that asks
//  REM: for how many were done so they could record indivitual chunks of a set within a routine".
//  REM: No new data: each set is a RepEntry on its exercise (startedAt = when the set began).
//  REM: Amber line 001 (2026-11-08): on iPhone and iPad each saved set also goes to Apple Health as a workout of its
//  REM: kind (HealthSets.swift). Mac and Apple TV record the set in Legend only.
//

import SwiftData
import SwiftUI

struct RoutineView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let challenge: Challenge

    @State private var index = 0
    @State private var setStart = Date.now
    /// A set was just timed: ask how many.
    @State private var asking = false
    /// A set was just saved: Another Set or Next.
    @State private var between = false
    @State private var typed = ""
    @State private var started = false
    /// Health said no to saving the last set (iPhone and iPad). The set is still logged.
    @State private var healthNote: String?

    // REM: amber 226: a skips exercise ("I didn't eat…") has nothing to time.
    private var goals: [ExerciseGoal] { challenge.sortedGoals.filter(\.unit.isTimed) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if goals.indices.contains(index) {
                        let goal = goals[index]
                        Text("Exercise \(index + 1) of \(goals.count)").font(AppFont.body).foregroundStyle(.secondary)
                        Text(goal.name).font(AppFont.heading)
                        Text("\(goal.unit.amount(goal.total(on: .now))) / \(goal.unit.amount(goal.dailyTarget))").font(AppFont.title).monospacedDigit()
                        if between {
                            afterSet(goal)
                        } else if asking {
                            howMany(goal)
                        } else {
                            timer
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle(challenge.title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(between ? "End Routine" : "Cancel") { dismiss() }.font(AppFont.bodyBold)
                }
            }
        }
        #if !os(macOS)
        .interactiveDismissDisabled(!between)
        #endif
        .onAppear {
            guard !started else { return }
            started = true
            // Start at the first exercise not met yet today.
            index = goals.firstIndex { $0.remaining(on: .now) > 0 } ?? 0
            setStart = .now
        }
    }

    private var timer: some View {
        VStack(spacing: 20) {
            TimelineView(.periodic(from: setStart, by: 1)) { context in
                Text(Duration.seconds(max(context.date.timeIntervalSince(setStart), 0).rounded(.down))
                    .formatted(.time(pattern: .minuteSecond)))
                    .font(AppFont.title).monospacedDigit()
                    .accessibilityLabel("Set time")
            }
            // REM: amber 237 (Rep Crew 4bb1184 + 8c89991), his word 2026-10-26: "yes start at 0 to match the watch".
            // REM: The count starts at 0, not at what's left; Save Set stays off until it's above 0.
            Button { typed = "0"; asking = true } label: {
                Text("Finish Set").font(AppFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(ButtonBlue.filled)
        }
    }

    private func howMany(_ goal: ExerciseGoal) -> some View {
        VStack(spacing: 16) {
            Text("How many \(goal.unit.rawValue) of \(goal.name.lowercased()) in that set?").font(AppFont.bodyBold).multilineTextAlignment(.center)
            TextField(goal.unit.title, text: $typed)
                .font(AppFont.title).multilineTextAlignment(.center)
                #if os(iOS)
                .keyboardType(goal.unit.takesDecimal ? .decimalPad : .numberPad)
                #endif
                .onSubmit { save(goal) }
                // Typing over the starting 0 replaces it: "0" then "2" reads 2, not 02.
                .onChange(of: typed) { _, text in
                    if text.count > 1, text.hasPrefix("0"), !text.hasPrefix("0.") { typed = String(text.dropFirst()) }
                }
            Button { save(goal) } label: {
                Text("Save Set").font(AppFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(ButtonBlue.filled)
            .disabled(goal.unit.count(from: typed) == nil)
        }
    }

    @ViewBuilder
    private func afterSet(_ goal: ExerciseGoal) -> some View {
        let left = goal.remaining(on: .now)
        VStack(spacing: 16) {
            Text(left == 0 ? "Done for today." : "\(goal.unit.label(left)) to go.").font(AppFont.bodyBold)
                .foregroundStyle(left == 0 ? Color.green : Color.primary)
            if let healthNote {
                Text(healthNote).font(AppFont.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            Button { newSet() } label: {
                Text("Another Set").font(AppFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .tint(ButtonBlue.text)
            if let next = nextIndex {
                Button { index = next; newSet() } label: {
                    Text("Next: \(goals[next].name)").font(AppFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(ButtonBlue.filled)
            } else {
                Button { dismiss() } label: {
                    Text("Finish Routine").font(AppFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(ButtonBlue.filled)
            }
        }
    }

    /// The next exercise after this one that isn't met yet today; nil when every one is met.
    private var nextIndex: Int? {
        guard goals.count > 1 else { return nil }
        for step in 1..<goals.count {
            let i = (index + step) % goals.count
            if goals[i].remaining(on: .now) > 0 { return i }
        }
        return nil
    }

    private func save(_ goal: ExerciseGoal) {
        guard let count = goal.unit.count(from: typed) else { return }
        let end = Date.now
        let entry = RepEntry(count: count, loggedAt: end)
        entry.startedAt = setStart
        entry.goal = goal
        context.insert(entry)
        try? context.save()
        typed = ""
        asking = false
        between = true
        #if os(iOS)
        // REM: amber line 001 (Health in Legend): the set is logged first; Health is extra, never a gate.
        let start = setStart, name = goal.name
        healthNote = nil
        Task {
            if HealthSets.available, !(await HealthSets.save(start: start, end: end, exercise: name, amount: count)) {
                // REM: Rep Crew shakedown bug 4 (2026-10-23): after a "no", Apple never asks again, so name the place.
                healthNote = "Your set is logged. To save sets to Health too, open the Health app, tap your picture, then Apps, then \(Client.appName), and turn on Workouts."
            }
        }
        #endif
    }

    private func newSet() {
        between = false
        asking = false
        healthNote = nil
        setStart = .now
    }
}
