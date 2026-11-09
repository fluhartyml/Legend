//
//  ExerciseUnit.swift
//  Legend
//
//  What an exercise counts: reps, steps, minutes, miles or laps.
//
//  REM: amber 220 (checklist #10, Rep Crew 8c90177), settled 2026-11-08 by the merge ruling. Same raw values as Rep Crew
//  REM: (stored in ExerciseGoal.unitName, an existing CD_unitName field), so records read the same in both apps. Miles
//  REM: are stored in tenths (scale 10) so "0.5" is a whole number. Rep Crew's skips/calories ("I didn't eat…", amber
//  REM: 226, checklist #16) and ounces (water, amber 227, #17) are their own lines and come with them.
//  REM: Calories joined with amber 102 (Rep Crew 215, 3079566): a calorie goal starts at 100 and steps by 10. Same raw
//  REM: value "calories" as Rep Crew. The "I didn't eat…" race (226) builds on it.
//

import Foundation

enum ExerciseUnit: String, CaseIterable, Identifiable {
    // REM: amber 226 (Rep Crew 423a539): SKIPS — Smitty's idea, his word 2026-11-01: the "i didn't eat. . . " challenge, "it
    // REM: can be infinite in possibilities for i didnt eat" · "yes build the i didn't eat challenge". One skip = one time you
    // REM: passed on something. Same raw value as Rep Crew's, stored in the existing unitName field: nothing to deploy.
    // REM: amber 227 (checklist #17, Rep Crew 631f1cd): OUNCES — Smitty's water challenge (his word 2026-11-01: "yes build
    // REM: the water challenge"). +8 a glass, +16 a bottle; From Health brings in today's water. Same raw value as Rep Crew's.
    case reps, steps, minutes, miles, laps, calories, skips, ounces

    var id: String { rawValue }

    init(stored: String?) { self = ExerciseUnit(rawValue: stored ?? "") ?? .reps }

    var title: String { rawValue.capitalized }

    var scale: Int { self == .miles ? 10 : 1 }

    func amount(_ count: Int) -> String {
        guard scale > 1 else { return count.formatted() }
        return (Double(count) / Double(scale)).formatted(.number.precision(.fractionLength(0...1)))
    }

    func label(_ count: Int) -> String {
        let one = count == scale
        let word: String = switch self {
        case .reps: one ? "rep" : "reps"
        case .steps: one ? "step" : "steps"
        case .minutes: one ? "minute" : "minutes"
        case .miles: one ? "mile" : "miles"
        case .laps: one ? "lap" : "laps"
        case .calories: one ? "calorie" : "calories"
        case .skips: one ? "skip" : "skips"
        case .ounces: one ? "ounce" : "ounces"
        }
        return "\(amount(count)) \(word)"
    }

    /// What was typed, in stored units (miles in tenths); nil if it isn't a positive number.
    func count(from text: String) -> Int? {
        let cleaned = text.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)
        guard let value = Double(cleaned), value > 0 else { return nil }
        let count = Int((value * Double(scale)).rounded())
        return count > 0 && count <= 1_000_000 ? count : nil
    }

    /// The two quick-add buttons, in stored units.
    var quickAdds: [Int] {
        switch self {
        case .reps, .minutes: [5, 10]
        case .steps: [500, 1000]
        case .miles: [5, 10]   // half a mile, one mile
        case .laps: [1, 5]
        case .calories: [10, 100]
        case .skips: [1]
        case .ounces: [8, 16]   // a glass, a bottle
        }
    }

    var targetRange: ClosedRange<Int> { self == .steps ? 100...100_000 : (self == .calories ? 10...10_000 : 1...10_000) }

    func targetStep(at target: Int) -> Int {
        switch self {
        case .steps: target < 2000 ? 100 : 500
        case .miles: 1
        case .ounces: 8
        case .calories: 10   // amber 102, his word 2026-11-02: "yes start at 100 step by 10"
        default: target < 20 ? 1 : (target < 100 ? 5 : 10)
        }
    }

    var startingTarget: Int {
        switch self {
        case .reps: 50
        case .steps: 10_000
        case .minutes: 30
        case .miles: 20
        case .laps: 10
        case .calories: 100
        case .skips: 1
        case .ounces: 64   // eight 8-ounce glasses
        }
    }

    var takesDecimal: Bool { scale > 1 }

    /// Counted by tapping, never timed: Start Routine skips it.
    var isTimed: Bool { self != .skips && self != .ounces }
    /// Logged through the "I didn't eat…" box (FoodLog.swift, amber 226): skips and calories skipped — Rep Crew's rule.
    var logsFood: Bool { self == .skips || self == .calories }
}

extension ExerciseGoal {
    var unit: ExerciseUnit {
        get { ExerciseUnit(stored: unitName) }
        set { unitName = newValue.rawValue }
    }
}
