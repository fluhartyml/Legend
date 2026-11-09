//
//  DailyStats.swift
//  Legend
//
//  What you did each day, to pull you back every day: the seal on a challenge's row (green when today is done, ×N
//  for today's sets), "3 sets · 445 reps · 12 min" for today and every day, and an Activity chart of every set.
//
//  REM: amber 243 (checklist #33, Rep Crew 6d15eab), settled 2026-11-08: Rep Crew's features merge into Legend, "legend
//  REM: bbs is the tie breaker". His word on Rep Crew, 2026-10-25: "to motivate daily participation we need to rework the
//  REM: checkmark seal glyph. it should show you did green checkmark xn of activity per day ... accumulated time of
//  REM: activity per day and maybe some sort of scatterpoint chart showing all activity over time".
//  REM: Time counts only what was really measured: a set timed with Start Routine (RepEntry.timedSeconds, DaySets.swift).
//  REM: Reps added with the + buttons have no time and add none. Never invent time.
//  REM: Two differences from Rep Crew, Claude's calls:
//  REM: · Rep Crew also counted Health workouts paired as Minutes. Pairing is line 238 (HealthMatch), which waits for the
//  REM:   move back to Rep Crew (iCloud schema), so it joins then. Rep Crew read old sets' length back from Health because
//  REM:   its sets timed before build 92 had no start; every Legend timed set has kept its start since 219, so none needed.
//  REM: · Legend challenges mix units (reps, ounces, miles…), so totals are per unit ("445 reps · 64 ounces"), not all
//  REM:   called reps, and the chart plots each amount in its own unit (miles as miles, not tenths).
//  REM: Nothing new is stored: everything is read from the RepEntry records the challenge already has.
//

import Charts
import SwiftData
import SwiftUI

extension Challenge {
    func entries(on date: Date) -> [RepEntry] {
        let cal = Calendar.current
        return allGoals.flatMap(\.allEntries).filter { cal.isDate($0.loggedAt, inSameDayAs: date) }
    }

    func sets(on date: Date) -> Int { entries(on: date).count }

    /// Measured seconds on `date`: timed sets only.
    func activeSeconds(on date: Date) -> Double {
        entries(on: date).reduce(0) { $0 + ($1.timedSeconds ?? 0) }
    }

    /// "445 reps · 64 ounces": each unit's total, in the challenge's exercise order.
    static func amounts(_ entries: [RepEntry]) -> [String] {
        var totals: [ExerciseUnit: Int] = [:]
        var order: [ExerciseUnit] = []
        for entry in entries {
            let unit = entry.goal?.unit ?? .reps
            if totals[unit] == nil { order.append(unit) }
            totals[unit, default: 0] += entry.count
        }
        return order.map { $0.label(totals[$0] ?? 0) }
    }

    /// "3 sets · 445 reps · 12 min", or nil for a day with nothing logged.
    func statsText(on date: Date) -> String? {
        let entries = entries(on: date)
        guard !entries.isEmpty else { return nil }
        var parts = ["\(entries.count) \(entries.count == 1 ? "set" : "sets")"] + Self.amounts(entries)
        let seconds = activeSeconds(on: date)
        if seconds >= 1 { parts.append(DailyStats.duration(seconds)) }
        return parts.joined(separator: " · ")
    }

    /// Every day from the start through today (or the last day).
    var daysSoFar: [Date] {
        let cal = Calendar.current
        let end = min(cal.startOfDay(for: .now), lastDay)
        var days: [Date] = []
        var day = startDate
        while day <= end {
            days.append(day)
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return days
    }
}

enum DailyStats {
    /// "45 sec", "12 min", "1 h 5 min".
    static func duration(_ seconds: Double) -> String {
        let total = Int(seconds)
        if total < 60 { return "\(total) sec" }
        let minutes = total / 60
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min"
    }
}

/// The seal on a challenge's row: green when the day is done, and how many sets you put in.
struct DaySeal: View {
    let challenge: Challenge
    let day: Date

    var body: some View {
        let complete = challenge.isComplete(on: day)
        let sets = challenge.sets(on: day)
        if complete || sets > 0 {
            HStack(spacing: 4) {
                Image(systemName: complete ? "checkmark.seal.fill" : "seal")
                    .foregroundStyle(complete ? .green : .secondary)
                if sets > 0 { Text("×\(sets)").monospacedDigit() }
            }
            .font(AppFont.heading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel((complete ? "Done today, " : "") + "\(sets) \(sets == 1 ? "set" : "sets")")
        }
    }
}

/// Every set of the challenge as a dot: when it was done and how much, one color per exercise.
struct ActivitySection: View {
    let challenge: Challenge

    private struct Point: Identifiable {
        let id: PersistentIdentifier
        let date: Date
        let amount: Double
        let exercise: String
    }

    private var points: [Point] {
        challenge.sortedGoals.flatMap { goal in
            goal.allEntries.map { Point(id: $0.persistentModelID, date: $0.loggedAt,
                                        amount: Double($0.count) / Double(goal.unit.scale), exercise: goal.name) }
        }
        .sorted { $0.date < $1.date }
    }

    var body: some View {
        let points = points
        if !points.isEmpty {
            Section {
                Chart(points) { point in
                    PointMark(x: .value("When", point.date), y: .value("Amount", point.amount))
                        .foregroundStyle(by: .value("Exercise", point.exercise))
                        .symbolSize(80)
                }
                .chartXScale(domain: challenge.startDate...(Calendar.current.date(byAdding: .day, value: 1, to: challenge.lastDay) ?? challenge.lastDay))
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: max(challenge.days / 4, 1))) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day()).font(AppFont.body)
                    }
                }
                .chartYAxis {
                    AxisMarks { _ in
                        AxisGridLine()
                        AxisValueLabel().font(AppFont.body)
                    }
                }
                .chartLegend(position: .bottom)
                .frame(height: 240)
                .padding(.vertical, 8)
                .accessibilityLabel("Every set of the challenge, amount by date")
                Text(totals).font(AppFont.body)
            } header: {
                Text("Activity").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            }
        }
    }

    /// "All days: 2,340 reps in 31 sets · 1 h 12 min".
    private var totals: String {
        let entries = challenge.allGoals.flatMap(\.allEntries)
        let seconds = challenge.daysSoFar.reduce(0) { $0 + challenge.activeSeconds(on: $1) }
        var text = "All days: \(Challenge.amounts(entries).joined(separator: " · ")) in \(entries.count) \(entries.count == 1 ? "set" : "sets")"
        if seconds >= 1 { text += " · " + DailyStats.duration(seconds) }
        return text
    }
}
