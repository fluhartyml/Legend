//
//  MixedTimedWorkout.swift
//  Legend
//
//  Merge blueprint 6.1 (amber D-006): a timed round workout, next to Start Routine.
//  REM: Smitty's "crossfit challenge", captured 2026-10-29 [Oct 29 1700 L883], built under a generic name: Mixed Timed
//  REM: Workout. No trademark words anywhere on screen (D-006; blueprint 8.2 sweeps for them).
//  REM: The two formats, in plain words (locked by him 2026-11-26, blueprint Q6):
//  REM:   "Most Rounds in a Time Limit" — as many rounds as you can before the time runs out
//  REM:   "Rounds Against the Clock"    — a set number of rounds, as fast as you can
//  REM: A round is the challenge's timed exercises, one after another. Each exercise you finish is a RepEntry with
//  REM: startedAt (DaySets.swift), and on iPhone and iPad a Health workout (HealthSets.swift), exactly like a Start Routine
//  REM: set. The format is chosen when starting, so nothing new is saved and there's no schema change.
//

import SwiftData
import SwiftUI

struct MixedTimedWorkoutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let challenge: Challenge

    enum Format: String, CaseIterable, Identifiable {
        case timeLimit, againstClock
        var id: String { rawValue }
        var title: String { self == .timeLimit ? "Most Rounds in a Time Limit" : "Rounds Against the Clock" }
        // REM: names locked by him 2026-11-26 19:37 CST (blueprint Q6); confirmed 2026-11-27 21:2x "fix the names".
        var blurb: String {
            self == .timeLimit ? "Do as many rounds as you can before the time runs out."
                               : "Do a set number of rounds as fast as you can."
        }
    }

    enum Stage { case setup, running, finished }

    @State private var stage = Stage.setup
    @State private var format = Format.timeLimit
    @State private var minutes = 10
    @State private var roundsGoal = 3

    @State private var workoutStart = Date.now
    @State private var exerciseStart = Date.now
    @State private var round = 1
    @State private var index = 0
    @State private var typed = ""
    /// When each finished round ended, for the summary.
    @State private var roundEnds: [Date] = []
    @State private var workoutEnd: Date?
    /// The time limit ran out mid-exercise: log what you did on it, then the workout ends.
    @State private var timeUp = false
    @State private var healthNote: String?

    // Same exercises Start Routine times (a "skips" exercise has nothing to time).
    private var goals: [ExerciseGoal] { challenge.sortedGoals.filter(\.unit.isTimed) }
    private var deadline: Date { workoutStart.addingTimeInterval(TimeInterval(minutes * 60)) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    switch stage {
                    case .setup: setup
                    case .running: running
                    case .finished: summary
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Mixed Timed Workout")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(stage == .running ? "End Workout" : "Close") {
                        if stage == .running { finish() } else { dismiss() }
                    }
                    .font(AppFont.bodyBold)
                }
            }
        }
        #if !os(macOS)
        .interactiveDismissDisabled(stage == .running)
        #endif
    }

    // MARK: Setup

    private var setup: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("One round is every exercise in \(challenge.title), one after another.").font(AppFont.body)
            Picker(selection: $format) {
                ForEach(Format.allCases) { Text($0.title).tag($0) }
            } label: {
                Text("Format").font(AppFont.bodyBold)
            }
            .pickerStyle(.inline)
            .accessibilityIdentifier("mixedFormat")
            Text(format.blurb).font(AppFont.body).foregroundStyle(.secondary)
            if format == .timeLimit {
                #if os(tvOS)
                // Apple TV has no Stepper: a picker of the same values.
                Picker(selection: $minutes) {
                    ForEach(1...60, id: \.self) { Text("\($0) min").tag($0) }
                } label: {
                    Text("Time limit").font(AppFont.bodyBold)
                }
                .accessibilityIdentifier("mixedMinutes")
                #else
                Stepper(value: $minutes, in: 1...60) {
                    Text("Time limit: \(minutes) min").font(AppFont.bodyBold)
                }
                .accessibilityIdentifier("mixedMinutes")
                #endif
            } else {
                #if os(tvOS)
                Picker(selection: $roundsGoal) {
                    ForEach(1...20, id: \.self) { Text("\($0)").tag($0) }
                } label: {
                    Text("Rounds").font(AppFont.bodyBold)
                }
                .accessibilityIdentifier("mixedRounds")
                #else
                Stepper(value: $roundsGoal, in: 1...20) {
                    Text("Rounds: \(roundsGoal)").font(AppFont.bodyBold)
                }
                .accessibilityIdentifier("mixedRounds")
                #endif
            }
            Button { start() } label: {
                Text("Start").font(AppFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(ButtonBlue.filled)
            .disabled(goals.isEmpty)
        }
    }

    private func start() {
        workoutStart = .now
        exerciseStart = .now
        round = 1
        index = 0
        typed = "0"
        roundEnds = []
        workoutEnd = nil
        timeUp = false
        stage = .running
    }

    // MARK: Running

    @ViewBuilder
    private var running: some View {
        if goals.indices.contains(index) {
            let goal = goals[index]
            TimelineView(.periodic(from: workoutStart, by: 1)) { tick in
                VStack(spacing: 4) {
                    Text(format == .timeLimit ? "Time left" : "Time").font(AppFont.body).foregroundStyle(.secondary)
                    Text(clock(at: tick.date)).font(AppFont.title).monospacedDigit()
                        .accessibilityLabel(format == .timeLimit ? "Time left" : "Workout time")
                }
                .onChange(of: tick.date) { _, now in
                    if format == .timeLimit, !timeUp, now >= deadline { timeUp = true }
                }
            }
            Text(format == .timeLimit ? "Round \(round)" : "Round \(round) of \(roundsGoal)").font(AppFont.heading)
            Text("Exercise \(index + 1) of \(goals.count): \(goal.name)").font(AppFont.bodyBold)
            if timeUp {
                Text("Time's up! Log what you did on this one.").font(AppFont.bodyBold).foregroundStyle(.orange)
            }
            Text("How many \(goal.unit.rawValue)?").font(AppFont.body)
            TextField(goal.unit.title, text: $typed)
                .font(AppFont.title).multilineTextAlignment(.center)
                #if os(iOS)
                .keyboardType(goal.unit.takesDecimal ? .decimalPad : .numberPad)
                #endif
                .onSubmit { next(goal) }
                .onChange(of: typed) { _, text in
                    if text.count > 1, text.hasPrefix("0"), !text.hasPrefix("0.") { typed = String(text.dropFirst()) }
                }
                .accessibilityIdentifier("mixedCount")
            Button { next(goal) } label: {
                Text(timeUp ? "Save and Finish" : index + 1 < goals.count ? "Next Exercise" : "Finish Round")
                    .font(AppFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(ButtonBlue.filled)
            .accessibilityIdentifier("mixedNext")
            Button { skip() } label: {
                Text("Skip This One").font(AppFont.body).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .tint(ButtonBlue.text)
            if let healthNote {
                Text(healthNote).font(AppFont.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        }
    }

    private func clock(at now: Date) -> String {
        let seconds = format == .timeLimit ? max(deadline.timeIntervalSince(now), 0) : max(now.timeIntervalSince(workoutStart), 0)
        return Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: .minuteSecond))
    }

    /// Logs this exercise (if any were done) and moves on.
    private func next(_ goal: ExerciseGoal) {
        if let count = goal.unit.count(from: typed), count > 0 { log(goal, count: count) }
        advance()
    }

    private func skip() { advance() }

    private func advance() {
        typed = "0"
        exerciseStart = .now
        if timeUp { finish(); return }
        if index + 1 < goals.count {
            index += 1
            return
        }
        roundEnds.append(.now)
        if format == .againstClock && round >= roundsGoal { finish(); return }
        round += 1
        index = 0
    }

    private func log(_ goal: ExerciseGoal, count: Int) {
        let end = Date.now
        let entry = RepEntry(count: count, loggedAt: end)
        entry.startedAt = exerciseStart
        entry.goal = goal
        context.insert(entry)
        try? context.save()
        #if os(iOS)
        // Same as a Start Routine set: logged first; Health is extra, never a gate.
        let start = exerciseStart, name = goal.name
        Task {
            if HealthSets.available, !(await HealthSets.save(start: start, end: end, exercise: name, amount: count)) {
                healthNote = "Your exercise is logged. To save it to Health too, open the Health app, tap your picture, then Apps, then \(Client.appName), and turn on Workouts."
            }
        }
        #endif
    }

    private func finish() {
        workoutEnd = .now
        stage = .finished
    }

    // MARK: Summary

    private var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Workout done.").font(AppFont.heading).foregroundStyle(.green)
            Text("\(roundEnds.count) \(roundEnds.count == 1 ? "round" : "rounds") finished"
                 + (index > 0 && roundEnds.count < round ? ", plus \(index) of \(goals.count) exercises of the next" : ""))
                .font(AppFont.bodyBold)
            ForEach(Array(roundEnds.enumerated()), id: \.offset) { number, end in
                let begin = number == 0 ? workoutStart : roundEnds[number - 1]
                HStack {
                    Text("Round \(number + 1)").font(AppFont.body)
                    Spacer()
                    Text(Duration.seconds(end.timeIntervalSince(begin).rounded(.down)).formatted(.time(pattern: .minuteSecond)))
                        .font(AppFont.body).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
            if let workoutEnd {
                HStack {
                    Text("Total time").font(AppFont.bodyBold)
                    Spacer()
                    Text(Duration.seconds(workoutEnd.timeIntervalSince(workoutStart).rounded(.down)).formatted(.time(pattern: .minuteSecond)))
                        .font(AppFont.bodyBold).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
            Text("Every exercise you logged is on today's board, and on iPhone and iPad in Health too.").font(AppFont.body)
                .foregroundStyle(.secondary)
            Button { dismiss() } label: {
                Text("Done").font(AppFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(ButtonBlue.filled)
        }
    }
}
