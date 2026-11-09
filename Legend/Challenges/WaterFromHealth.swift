//
//  WaterFromHealth.swift
//  Legend
//
//  REM: amber 227 (checklist #17, Rep Crew 631f1cd): Smitty's water challenge (his word 2026-11-01: "yes build the water
//  REM: challenge"). From Health reads today's water from the Health app and logs whatever is new since the last time, so
//  REM: tapping twice never counts it twice. Health has only the water someone logs there; the Apple Watch doesn't measure it.
//  REM: Rep Crew marks a Health entry with RepEntry.note; Legend's RepEntry has no note field and his word 2026-11-08 21:3x
//  REM: is "icloud container mods should wait till the transition back to repcrew". So a Health entry is marked with the
//  REM: existing startedAt field set to .distantPast. Water is never timed (isTimed is false), so Start Routine never
//  REM: writes startedAt on it. At the move back to Rep Crew, these become note = "From Health".
//  REM: iPhone and iPad only: the Mac and Apple TV have no Health store.
//

#if os(iOS)
import SwiftUI
import SwiftData

struct WaterFromHealthButton: View {
    @Environment(\.modelContext) private var context
    let goal: ExerciseGoal
    @State private var reading = false
    @State private var result: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { Task { await bringIn() } } label: {
                Label("From Health", systemImage: "heart.fill").font(AppFont.bodyBold)
            }
            .buttonStyle(.bordered)
            .tint(ButtonBlue.text)
            .disabled(reading)
            .accessibilityLabel("Water from Health")
            if let result {
                Text(result).font(AppFont.body).foregroundStyle(.secondary)
            }
        }
    }

    private func bringIn() async {
        reading = true
        defer { reading = false }
        guard let health = await HealthSets.waterToday() else {
            result = "No water in Health today."
            return
        }
        // Only what Health has beyond what's already been brought in from Health today.
        let fromHealth = goal.allEntries
            .filter { Calendar.current.isDateInToday($0.loggedAt) && $0.startedAt == Self.mark }
            .reduce(0) { $0 + $1.count }
        let new = health - fromHealth
        guard new > 0 else {
            result = "Nothing new in Health. Health has \(ExerciseUnit.ounces.label(health)) today."
            return
        }
        let entry = RepEntry(count: new)
        entry.startedAt = Self.mark
        entry.goal = goal
        context.insert(entry)
        try? context.save()
        result = "Added \(ExerciseUnit.ounces.label(new)) from Health."
    }

    /// Marks an entry that came from Health, so the next read adds only the difference.
    static let mark = Date.distantPast
}
#endif
