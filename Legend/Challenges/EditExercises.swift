//
//  EditExercises.swift
//  Legend
//
//  Change a running challenge's units and daily goals.
//
//  REM: amber 221 (checklist #11, Rep Crew e5dcea4), settled 2026-11-08 by the merge ruling. His ask in Rep Crew,
//  REM: 2026-10-25, on the Walking Challenge ("1 rep a day"): "i need to edit the units from reps to something else
//  REM: think it should be time?" → "yes build it". As in Rep Crew, only unit and goal change: reps already logged stay
//  REM: the numbers they were. "Members follow" needs shared challenges (amber 214) and comes with them.
//  REM: checklist #11, his "yes build both in legend" 2026-11-27 21:5x: Save writes the new goals to the challenge's shared
//  REM: record (SharedChallenges.publish), and every member's copy follows on their next refresh (followLeaders).
//

#if !os(tvOS)
import SwiftData
import SwiftUI

struct EditExercises: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: Session
    let challenge: Challenge

    private struct Row: Identifiable {
        let id: PersistentIdentifier
        let name: String
        var unit: ExerciseUnit
        var target: Int
    }

    @State private var rows: [Row] = []

    var body: some View {
        NavigationStack {
            Form {
                ForEach($rows) { $row in
                    Section {
                        Picker(selection: $row.unit) {
                            ForEach(ExerciseUnit.allCases) { Text($0.title).font(AppFont.body).tag($0) }
                        } label: { Text("Counts").font(AppFont.body) }
                        .onChange(of: row.unit) { _, unit in row.target = unit.startingTarget }
                        Stepper(value: $row.target, in: row.unit.targetRange, step: row.unit.targetStep(at: row.target)) {
                            Text("\(row.unit.label(row.target)) a day").font(AppFont.body)
                        }
                    } header: {
                        Text(row.name).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                    }
                }
                Section {
                    Text(challenge.crewID.isEmpty ? "Reps you already logged stay as they are."
                         : "Everyone in this challenge gets the new goals. Reps already logged stay as they are.")
                        .font(AppFont.body).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Edit Exercises")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.font(AppFont.body) }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.font(AppFont.bodyBold) }
            }
            .onAppear {
                if rows.isEmpty {
                    rows = challenge.sortedGoals.map { Row(id: $0.persistentModelID, name: $0.name, unit: $0.unit, target: $0.dailyTarget) }
                }
            }
        }
    }

    private func save() {
        for row in rows {
            guard let goal = challenge.allGoals.first(where: { $0.persistentModelID == row.id }) else { continue }
            goal.unit = row.unit
            goal.dailyTarget = row.target
        }
        try? context.save()
        let handle = session.me?.handle ?? ""
        Task {
            guard let key = await SharedChallenges.crewKey() else { return }
            await SharedChallenges.publish(challenge, crewKey: key, handle: handle)
        }
        dismiss()
    }
}
#endif
