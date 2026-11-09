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

// MARK: - Amber 030 / 030.1: one-tap icon groups

/// REM: amber 030 / 030.1, his word 2026-11-06: "both apps" — one-tap icon groups, "each with a + to add your own and a
/// REM: button to fold it away" (Daylio, IMG_0792–0793), "using the groups you picked at setup (003.1)". Rep Crew's part:
/// REM: the exercises you did. Your own exercises and the folded groups are kept on this device.
enum ExerciseGroups {
    static let customKey = "customExercises"     // "kind|name|unit" joined by newlines
    static let foldedKey = "foldedExerciseKinds" // raw values joined by commas

    static func custom(_ stored: String, for kind: ExerciseKind) -> [(name: String, unit: ExerciseUnit)] {
        stored.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 3, parts[0] == kind.rawValue, !parts[1].isEmpty else { return nil }
            return (parts[1], ExerciseUnit(stored: parts[2]))
        }
    }

    static func adding(_ name: String, unit: ExerciseUnit, to kind: ExerciseKind, in stored: String) -> String {
        let clean = name.replacingOccurrences(of: "|", with: " ").replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return stored }
        let line = "\(kind.rawValue)|\(clean)|\(unit.rawValue)"
        return stored.isEmpty ? line : stored + "\n" + line
    }
}

/// The groups in New Challenge: each picked kind with its icon, its one-tap exercises (Legend's and yours), a + to add
/// your own, and a button to fold it away.
struct ExerciseGroupsPicker: View {
    let pick: (String, ExerciseUnit) -> Void
    @AppStorage(ExerciseKind.storageKey) private var kinds = ""
    @AppStorage(ExerciseGroups.customKey) private var custom = ""
    @AppStorage(ExerciseGroups.foldedKey) private var folded = ""
    @State private var addingTo: ExerciseKind?
    @State private var newName = ""

    var body: some View {
        let picked = ExerciseKind.picked(from: kinds)
        let foldedSet = Set(folded.split(separator: ",").map(String.init))
        VStack(alignment: .leading, spacing: 12) {
            ForEach(ExerciseKind.allCases.filter(picked.contains)) { kind in
                let isFolded = foldedSet.contains(kind.rawValue)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(kind.title, systemImage: kind.icon).font(AppFont.bodyBold)
                        Spacer()
                        Button { newName = ""; addingTo = kind } label: { Image(systemName: "plus.circle.fill").font(AppFont.heading) }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Add to \(kind.title)")
                        Button { toggle(kind, foldedSet) } label: {
                            Image(systemName: isFolded ? "chevron.right" : "chevron.down").font(AppFont.heading)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(isFolded ? "Open \(kind.title)" : "Fold \(kind.title)")
                    }
                    if !isFolded {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(unique(kind.exercises + ExerciseGroups.custom(custom, for: kind)), id: \.name) { item in
                                    Button { pick(item.name, item.unit) } label: { Text(item.name).font(AppFont.body) }
                                        .buttonStyle(.bordered)
                                        .tint(ButtonBlue.text)
                                }
                            }
                        }
                    }
                }
            }
        }
        .alert("Add an exercise", isPresented: Binding(get: { addingTo != nil }, set: { if !$0 { addingTo = nil } })) {
            TextField("Name, like Lunges", text: $newName)
            Button("Add") {
                if let kind = addingTo {
                    custom = ExerciseGroups.adding(newName, unit: kind.exercises.first?.unit ?? .reps, to: kind, in: custom)
                }
                addingTo = nil
            }
            Button("Cancel", role: .cancel) { addingTo = nil }
        } message: {
            Text(addingTo.map { "It joins \($0.title) as a one-tap exercise." } ?? "")
        }
    }

    /// One button per name (adding a name twice shows it once).
    private func unique(_ items: [(name: String, unit: ExerciseUnit)]) -> [(name: String, unit: ExerciseUnit)] {
        var seen = Set<String>()
        return items.filter { seen.insert($0.name.lowercased()).inserted }
    }

    private func toggle(_ kind: ExerciseKind, _ set: Set<String>) {
        var next = set
        if next.contains(kind.rawValue) { next.remove(kind.rawValue) } else { next.insert(kind.rawValue) }
        folded = next.sorted().joined(separator: ",")
    }
}
