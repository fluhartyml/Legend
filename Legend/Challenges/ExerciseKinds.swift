//
//  ExerciseKinds.swift
//  Legend
//
//  Pick what you do: a checklist of exercise kinds. New Challenge offers one-tap exercises only from the kinds you
//  picked. Set on the "Before you start" screen (iPhone, iPad) and changeable any time in Settings.
//
//  REM: amber 003 / 003.1, his word 2026-11-06: "all three apps" — "a checklist of groups, so the app only shows the ones
//  REM: you picked" (Daylio, IMG_0789–0790); the same checklist in Settings so you can change it later (002.2).
//  REM: Rep Crew's part is "exercise types". Legend's exercises are typed by name, so the kinds below are Claude's design
//  REM: call (2026-11-08, his "why are you waiting on me?"): five kinds, each with a few one-tap names. Typing any name
//  REM: still works; the picks only decide which one-tap names show. Nothing is ever hidden from a challenge.
//  REM: Kept on this device (@AppStorage). All kinds are on until you change them.
//

import SwiftUI

enum ExerciseKind: String, CaseIterable, Identifiable {
    case strength, walkingRunning, cycling, swimming, yogaStretching

    var id: String { rawValue }

    static let storageKey = "exerciseKinds"
    /// Stored as the picked raw values joined by commas. Empty string = every kind (the default).
    static func picked(from stored: String) -> Set<ExerciseKind> {
        let kinds = Set(stored.split(separator: ",").compactMap { ExerciseKind(rawValue: String($0)) })
        return kinds.isEmpty ? Set(allCases) : kinds
    }
    static func store(_ kinds: Set<ExerciseKind>) -> String {
        allCases.filter(kinds.contains).map(\.rawValue).joined(separator: ",")
    }

    var title: String {
        switch self {
        case .strength: "Strength"
        case .walkingRunning: "Walking and running"
        case .cycling: "Cycling"
        case .swimming: "Swimming"
        case .yogaStretching: "Yoga and stretching"
        }
    }

    var icon: String {
        switch self {
        case .strength: "dumbbell.fill"
        case .walkingRunning: "figure.walk"
        case .cycling: "bicycle"
        case .swimming: "figure.pool.swim"
        case .yogaStretching: "figure.yoga"
        }
    }

    /// The one-tap exercises: a name and what it counts. Names match Health's workout kinds (HealthSets.activityType).
    var exercises: [(name: String, unit: ExerciseUnit)] {
        switch self {
        case .strength: [("Push-ups", .reps), ("Sit-ups", .reps), ("Squats", .reps), ("Pull-ups", .reps)]
        case .walkingRunning: [("Walk", .steps), ("Run", .miles)]
        case .cycling: [("Bike Ride", .miles)]
        case .swimming: [("Swim", .laps)]
        case .yogaStretching: [("Yoga", .minutes), ("Stretching", .minutes)]
        }
    }
}

/// The checklist: one toggle per kind. At least one stays on (turning off the last turns them all back on).
struct ExerciseKindsChecklist: View {
    @AppStorage(ExerciseKind.storageKey) private var stored = ""

    var body: some View {
        let picked = ExerciseKind.picked(from: stored)
        ForEach(ExerciseKind.allCases) { kind in
            Toggle(isOn: Binding(
                get: { picked.contains(kind) },
                set: { on in
                    var next = picked
                    if on { next.insert(kind) } else { next.remove(kind) }
                    stored = next.isEmpty ? "" : ExerciseKind.store(next)
                })) {
                Label(kind.title, systemImage: kind.icon).font(AppFont.body)
            }
            .accessibilityIdentifier("kind-\(kind.rawValue)")
        }
    }
}
