//
//  ChallengesScreen.swift
//  Legend
//
//  Main Menu → Challenges: your challenges, a new one, and each challenge's page where you log reps and see what's left.
//
//  REM: amber line 211 (checklist #1): "Solo daily challenges: create, log reps, what's left." Settled 2026-11-08 by the
//  REM: merge ruling. Line 192, his word 2026-11-08: challenges are their own menu, not Doors, and any user can make one.
//  REM: The rep buttons (+5, +10, Other, + daily goal, undo) are line 212 — the next piece, not this one.
//

import SwiftData
import SwiftUI

struct ChallengesScreen: View {
    @Query(sort: \Challenge.startDate, order: .reverse) private var challenges: [Challenge]
    @State private var creating = false

    private var active: [Challenge] { challenges.filter(\.isActive) }
    private var upcoming: [Challenge] { challenges.filter { !$0.hasStarted } }
    private var finished: [Challenge] { challenges.filter(\.isFinished) }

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
            if challenges.isEmpty {
                Section {
                    Text("No challenges yet. A challenge is a set of exercises with a daily goal, for as many days as you choose.")
                        .font(AppFont.body)
                }
            }
            section("Active", active)
            section("Starting Soon", upcoming)
            section("Finished", finished)
        }
        .navigationTitle("Challenges")
        #if !os(tvOS)
        .sheet(isPresented: $creating) { NewChallenge() }
        #endif
    }

    @ViewBuilder
    private func section(_ title: String, _ list: [Challenge]) -> some View {
        if !list.isEmpty {
            Section {
                ForEach(list) { challenge in
                    NavigationLink { ChallengeDetail(challenge: challenge) } label: { ChallengeRow(challenge: challenge) }
                }
            } header: {
                Text(title).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            }
        }
    }
}

private struct ChallengeRow: View {
    let challenge: Challenge

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(challenge.title).font(AppFont.bodyBold)
            Text(detail).font(AppFont.body).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var detail: String {
        if let day = challenge.dayNumber() {
            let done = challenge.isComplete(on: .now) ? " · done today" : ""
            return "Day \(day) of \(challenge.days)\(done)"
        }
        return challenge.dateRange
    }
}

// MARK: - One challenge

struct ChallengeDetail: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let challenge: Challenge
    @State private var confirmDelete = false

    var body: some View {
        List {
            Section {
                Text(status).font(AppFont.body)
            }
            ForEach(challenge.sortedGoals) { goal in
                GoalSection(goal: goal, today: challenge.isActive)
            }
            #if !os(tvOS)
            Section {
                Button("Delete Challenge", role: .destructive) { confirmDelete = true }
                    .font(AppFont.body)
            }
            #endif
        }
        .navigationTitle(challenge.title)
        .confirmationDialog("Delete \(challenge.title)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                context.delete(challenge)
                try? context.save()
                dismiss()
            }
        } message: {
            Text("Its reps go with it, on every device signed in to your iCloud.").font(AppFont.body)
        }
    }

    private var status: String {
        if let day = challenge.dayNumber() {
            return challenge.isComplete(on: .now) ? "Day \(day) of \(challenge.days). Today is done." : "Day \(day) of \(challenge.days). \(challenge.dateRange)."
        }
        return challenge.hasStarted ? "Finished. \(challenge.dateRange)." : "Starts \(challenge.startDate.formatted(date: .complete, time: .omitted))."
    }
}

private struct GoalSection: View {
    @Environment(\.modelContext) private var context
    let goal: ExerciseGoal
    let today: Bool
    @State private var typed = ""

    var body: some View {
        Section {
            HStack {
                Text("Today").font(AppFont.body)
                Spacer()
                Text("\(goal.total(on: .now)) of \(goal.dailyTarget)").font(AppFont.bodyBold)
            }
            .accessibilityElement(children: .combine)
            Text(goal.isMet(on: .now) ? "Done for today." : "\(goal.remaining(on: .now)) to go.")
                .font(AppFont.bodyBold)
                .foregroundStyle(goal.isMet(on: .now) ? Color.green : Color.primary)
            if today {
                HStack(spacing: 12) {
                    TextField("Reps", text: $typed)
                        .font(AppFont.body)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                        .accessibilityLabel("Reps for \(goal.name)")
                    Button("Log") { log() }
                        .font(AppFont.bodyBold)
                        .buttonStyle(.bordered)
                        .tint(ButtonBlue.text)
                        .disabled(count == nil)
                }
            }
        } header: {
            Text(goal.name).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
    }

    private var count: Int? {
        guard let n = Int(typed.trimmingCharacters(in: .whitespaces)), n > 0, n <= 100_000 else { return nil }
        return n
    }

    private func log() {
        guard let count else { return }
        let entry = RepEntry(count: count)
        entry.goal = goal
        context.insert(entry)
        try? context.save()
        typed = ""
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
    @State private var days = 30
    @State private var exercises: [Draft] = [Draft()]

    struct Draft: Identifiable {
        let id = UUID()
        var name = ""
        var target = 10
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
                ForEach($exercises) { $draft in
                    Section {
                        TextField("Exercise, like Push-ups", text: $draft.name).font(AppFont.body)
                        Stepper(value: $draft.target, in: 1...10_000) { Text("\(draft.target) a day").font(AppFont.body) }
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
        context.insert(challenge)
        for (order, draft) in exercises.enumerated() {
            let name = draft.name.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            let goal = ExerciseGoal(name: name, dailyTarget: draft.target, order: order)
            goal.challenge = challenge
            context.insert(goal)
        }
        try? context.save()
        dismiss()
    }
}
#endif
