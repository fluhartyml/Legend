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
//  REM: Kept on this device (@AppStorage). Until you turn some on, New Challenge offers every kind (LF-003 below).
//

import SwiftUI

// REM: LF-003, his words (Legend 175): "What do you do? It's not a job application. What are your interests or what can rep
// REM: crew accountability do to assist your health journey" · "we cant word it to be scary of non fitness people a grandma
// REM: mall walker would be scared away from the app" · "walking and running have moderations actually all of these do so we
// REM: need to try and be inclusive to low energy and high active users" · "chair exercises" · "we need to organize that quick
// REM: assesment so its not a full screens worth of toggles that scrolls for screen lengths and screen lengths but have
// REM: reveals triggered by previous toggle selections like walking triggers what intensity of walking do you have you
// REM: regularly walked in the past week or day swimming triggers are you an olympic level swimmer an open water or
// REM: triathletic swimmer an ocasional beach swimmer do you have access to a munipal or private swiming pool?" · "walking are
// REM: you a dog walker?"
// REM: So: Chair exercises joins the kinds, gentlest first. Only the kinds show; turning one on opens its few questions right
// REM: under it. Answers are kept on this device beside the kinds (@AppStorage "exerciseAnswers", new key, old data loads
// REM: as is) and shape New Challenge's one-tap exercises (exercises(answers:)). Running stays inside "Walking and running"
// REM: (its stored value is unchanged, so earlier picks still load) and gets its own question there.
// REM: Conservative call: the checklist now starts with nothing on and shows only what you turned on, so the assessment
// REM: stays short; with nothing on, New Challenge still offers every kind, exactly as before (empty = every kind).

enum ExerciseKind: String, CaseIterable, Identifiable {
    // Gentlest first (LF-003); raw values are what's stored, so the order can change freely.
    case walkingRunning, chair, yogaStretching, strength, cycling, swimming

    var id: String { rawValue }

    static let storageKey = "exerciseKinds"
    /// Stored as the picked raw values joined by commas. Empty string = every kind (the default).
    static func picked(from stored: String) -> Set<ExerciseKind> {
        let kinds = chosen(from: stored)
        return kinds.isEmpty ? Set(allCases) : kinds
    }
    /// Only what you turned on (empty when you haven't picked anything): what the checklist shows.
    static func chosen(from stored: String) -> Set<ExerciseKind> {
        Set(stored.split(separator: ",").compactMap { ExerciseKind(rawValue: String($0)) })
    }
    static func store(_ kinds: Set<ExerciseKind>) -> String {
        allCases.filter(kinds.contains).map(\.rawValue).joined(separator: ",")
    }

    var title: String {
        switch self {
        case .strength: "Strength"
        case .walkingRunning: "Walking and running"
        case .chair: "Chair exercises"
        case .cycling: "Cycling"
        case .swimming: "Swimming"
        case .yogaStretching: "Yoga and stretching"
        }
    }

    var icon: String {
        switch self {
        case .strength: "dumbbell.fill"
        case .walkingRunning: "figure.walk"
        case .chair: "chair.fill"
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
        case .chair: [("Seated Marching", .minutes), ("Seated Arm Raises", .reps), ("Chair Stands", .reps)]
        case .cycling: [("Bike Ride", .miles)]
        case .swimming: [("Swim", .laps)]
        case .yogaStretching: [("Yoga", .minutes), ("Stretching", .minutes)]
        }
    }

    /// The one-tap exercises shaped by your answers: a few added, and one dropped when it doesn't fit you.
    func exercises(answers: ExerciseAnswers) -> [(name: String, unit: ExerciseUnit)] {
        var list = exercises
        func add(_ name: String, _ unit: ExerciseUnit) { list.append((name, unit)) }
        func drop(_ name: String) { list.removeAll { $0.name == name } }
        switch self {
        case .walkingRunning:
            if answers["dogWalker"] == "yes" { add("Dog Walk", .steps) }
            if answers["walkPace"] == "power" { add("Hike", .miles) }
            if answers["runs"] == "no" { drop("Run") }
        case .chair:
            if ["seated", "wheelchair"].contains(answers["chairStyle"]) { drop("Chair Stands") }
        case .yogaStretching:
            break
        case .strength:
            if answers["strengthWay"] == "body" { add("Wall Push-ups", .reps) }
        case .cycling:
            if answers["rideKind"] == "stationary" { add("Stationary Bike", .minutes) }
        case .swimming:
            if answers["swimKind"] == "gentle" { add("Water Aerobics", .minutes) }
            if answers["swimKind"] == "openWater" { add("Open Water Swim", .minutes) }
        }
        return list
    }

    /// The few questions that open under this kind when you turn it on, gentlest answer first.
    var questions: [ExerciseQuestion] {
        switch self {
        case .walkingRunning: [
            .init(id: "walkPace", text: "How do you like to walk?", short: "Walking pace", choices: [
                .init(id: "stroll", text: "A gentle stroll", short: "Gentle stroll"),
                .init(id: "brisk", text: "A brisk walk", short: "Brisk walk"),
                .init(id: "power", text: "A power walk or a hike", short: "Power walk")]),
            .init(id: "walkedWeek", text: "Have you walked regularly in the past week?", short: "Walked lately", choices: [
                .init(id: "notYet", text: "Not yet, and that's fine", short: "Not yet"),
                .init(id: "some", text: "A few times", short: "A few times"),
                .init(id: "daily", text: "Most days", short: "Most days")]),
            .init(id: "dogWalker", text: "Do you walk a dog?", short: "Dog walker", choices: [
                .init(id: "yes", text: "Yes", short: "Yes"),
                .init(id: "no", text: "No", short: "No")]),
            .init(id: "runs", text: "Do you run too?", short: "Running", choices: [
                .init(id: "no", text: "No, walking suits me", short: "No running"),
                .init(id: "sometimes", text: "Now and then, an easy jog", short: "Easy jog"),
                .init(id: "regular", text: "Yes, I run regularly", short: "Run regularly"),
                .init(id: "races", text: "Yes, I train for races", short: "Train for races")]),
        ]
        case .chair: [
            .init(id: "chairStyle", text: "Which fits you best?", short: "Chair style", choices: [
                .init(id: "seated", text: "Moves done sitting down", short: "Sitting down"),
                .init(id: "wheelchair", text: "I use a wheelchair", short: "Wheelchair"),
                .init(id: "balance", text: "A chair for balance and stand-ups", short: "Balance and stand-ups"),
                .init(id: "desk", text: "Quick moves at my desk", short: "Desk moves")]),
            .init(id: "chairTime", text: "How long feels right?", short: "How long", choices: [
                .init(id: "five", text: "About 5 minutes", short: "5 minutes"),
                .init(id: "fifteen", text: "About 15 minutes", short: "15 minutes"),
                .init(id: "thirty", text: "30 minutes or more", short: "30 minutes")]),
        ]
        case .yogaStretching: [
            .init(id: "yogaStyle", text: "Which describes you?", short: "Yoga style", choices: [
                .init(id: "gentle", text: "Gentle stretching to loosen up", short: "Gentle stretching"),
                .init(id: "sometimes", text: "Yoga now and then, at home or in a class", short: "Yoga sometimes"),
                .init(id: "regular", text: "A regular yoga practice", short: "Regular yoga"),
                .init(id: "power", text: "Power or hot yoga", short: "Power yoga")]),
        ]
        case .strength: [
            .init(id: "strengthWay", text: "How do you like to build strength?", short: "Strength style", choices: [
                .init(id: "body", text: "Your own body weight, like wall push-ups or squats", short: "Body weight"),
                .init(id: "bands", text: "Light weights or bands", short: "Light weights"),
                .init(id: "gym", text: "At a gym with weights", short: "Gym weights"),
                .init(id: "heavy", text: "Heavy lifting or competing", short: "Heavy lifting")]),
            .init(id: "strengthOften", text: "How often?", short: "How often", choices: [
                .init(id: "starting", text: "Just getting started", short: "Getting started"),
                .init(id: "weekly", text: "Once or twice a week", short: "Weekly"),
                .init(id: "most", text: "Most days", short: "Most days")]),
        ]
        case .cycling: [
            .init(id: "rideKind", text: "How do you ride?", short: "Riding style", choices: [
                .init(id: "stationary", text: "A stationary or indoor bike", short: "Indoor bike"),
                .init(id: "easy", text: "Easy rides around the neighborhood", short: "Easy rides"),
                .init(id: "commute", text: "I ride to get places", short: "Ride to places"),
                .init(id: "long", text: "Long rides, group rides or racing", short: "Long rides")]),
        ]
        case .swimming: [
            .init(id: "swimKind", text: "Which describes you?", short: "Swimming style", choices: [
                .init(id: "gentle", text: "Water walking or water aerobics", short: "Water aerobics"),
                .init(id: "occasional", text: "An occasional beach or pool swimmer", short: "Occasional swimmer"),
                .init(id: "laps", text: "A regular lap swimmer", short: "Lap swimmer"),
                .init(id: "openWater", text: "Open water or triathlon", short: "Open water"),
                .init(id: "competitive", text: "A competitive swimmer", short: "Competitive swimmer")]),
            .init(id: "pool", text: "Do you have a pool you can use?", short: "Pool access", choices: [
                .init(id: "public", text: "Yes, a public pool", short: "Public pool"),
                .init(id: "private", text: "Yes, a private or club pool", short: "Private pool"),
                .init(id: "none", text: "Not right now", short: "No pool")]),
        ]
        }
    }
}

/// One follow-up question: its answers are single choice. `short` is the 1–3 word accessibility label.
struct ExerciseQuestion: Identifiable {
    struct Choice: Identifiable { let id: String; let text: String; let short: String }
    let id: String
    let text: String
    let short: String
    let choices: [Choice]
}

/// Your answers to the follow-up questions, kept on this device as "question=choice" lines.
struct ExerciseAnswers {
    static let storageKey = "exerciseAnswers"
    private(set) var values: [String: String]

    init(_ stored: String) {
        var values: [String: String] = [:]
        for line in stored.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1).map(String.init)
            if parts.count == 2 { values[parts[0]] = parts[1] }
        }
        self.values = values
    }

    subscript(question: String) -> String? { values[question] }

    /// Tapping the answer you already have clears it.
    func choosing(_ choice: String, for question: String) -> String {
        var next = values
        next[question] = next[question] == choice ? nil : choice
        return next.keys.sorted().map { "\($0)=\(next[$0] ?? "")" }.joined(separator: "\n")
    }
}

/// The checklist: one toggle per kind; turning one on opens its few questions right under it (LF-003).
/// Nothing on = New Challenge offers every kind.
struct ExerciseKindsChecklist: View {
    @AppStorage(ExerciseKind.storageKey) private var stored = ""
    @AppStorage(ExerciseAnswers.storageKey) private var answersStored = ""

    var body: some View {
        let chosen = ExerciseKind.chosen(from: stored)
        let answers = ExerciseAnswers(answersStored)
        ForEach(ExerciseKind.allCases) { kind in
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: Binding(
                    get: { chosen.contains(kind) },
                    set: { on in
                        var next = chosen
                        if on { next.insert(kind) } else { next.remove(kind) }
                        withAnimation(.easeInOut(duration: 0.25)) { stored = ExerciseKind.store(next) }
                    })) {
                    Label(kind.title, systemImage: kind.icon).font(AppFont.body)
                }
                .accessibilityLabel(kind.title)
                .accessibilityIdentifier("kind-\(kind.rawValue)")

                if chosen.contains(kind) {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(kind.questions) { question in
                            questionView(question, answers: answers)
                        }
                    }
                    .padding(.leading, 12)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    private func questionView(_ question: ExerciseQuestion, answers: ExerciseAnswers) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(question.text).font(AppFont.bodyBold)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ForEach(question.choices) { choice in
                let isOn = answers[question.id] == choice.id
                Button {
                    answersStored = answers.choosing(choice.id, for: question.id)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isOn ? ButtonBlue.text : Color.secondary)
                            .accessibilityHidden(true)
                        Text(choice.text).foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .font(AppFont.body)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(choice.short)
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("answer-\(question.id)-\(choice.id)")
            }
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
    @AppStorage(ExerciseAnswers.storageKey) private var answers = ""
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
                                ForEach(unique(kind.exercises(answers: ExerciseAnswers(answers)) + ExerciseGroups.custom(custom, for: kind)), id: \.name) { item in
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
