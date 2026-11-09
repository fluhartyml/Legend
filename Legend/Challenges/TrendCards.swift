//
//  TrendCards.swift
//  Legend
//
//  The card stack at the top of Challenges: one rounded card per thing you count (reps, steps, minutes, miles, laps),
//  each with its title, today's number on the right, and a chart of the last seven days.
//
//  REM: amber 005 / 005.1, his word 2026-11-06: "all but media works" — "card-stack home screen: one scrolling column of
//  REM: rounded cards, each with a title, its number on the right, and a chart" (ActivityTracker Trends, IMG_0782–0785).
//  REM: Rep Crew's part ("reps, calories, steps"). Where it goes is Claude's call by his merge ruling 2026-11-08 ("legend
//  REM: bbs is the tie breaker"): Legend's Home is the BBS menu, so the cards lead the Challenges screen instead of
//  REM: replacing Home. Calories come with line 226 (Legend has no calorie unit yet). A unit shows only once a
//  REM: challenge counts it. Longer periods (week, month, year) are line 020.
//

import Charts
import SwiftUI

struct TrendCards: View {
    let challenges: [Challenge]
    /// The day the header (DayHeader, amber 007) has chosen. The cards show it and the six days before.
    var day: Date = .now

    /// The units your challenges count, in the units' own order.
    private var units: [ExerciseUnit] {
        let used = Set(challenges.flatMap(\.allGoals).map(\.unit))
        return ExerciseUnit.allCases.filter(used.contains)
    }

    var body: some View {
        ForEach(units) { unit in
            TrendCard(unit: unit, day: day, entries: challenges.flatMap(\.allGoals).filter { $0.unit == unit }.flatMap(\.allEntries))
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
        }
    }
}

private struct TrendCard: View {
    let unit: ExerciseUnit
    let day: Date
    let entries: [RepEntry]

    private struct Day: Identifiable {
        let date: Date
        let count: Int
        var id: Date { date }
    }

    /// The chosen day and the six before it, oldest first.
    private var days: [Day] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: day)
        return (0..<7).reversed().compactMap { back in
            guard let day = cal.date(byAdding: .day, value: -back, to: today) else { return nil }
            let count = entries.filter { cal.isDate($0.loggedAt, inSameDayAs: day) }.reduce(0) { $0 + $1.count }
            return Day(date: day, count: count)
        }
    }

    var body: some View {
        let week = days
        let today = week.last?.count ?? 0
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(unit.title).font(AppFont.heading)
                Spacer()
                Text(unit.amount(today)).font(AppFont.title).monospacedDigit()
            }
            Text(Calendar.current.isDateInToday(day) ? "Today" : day.formatted(.dateTime.weekday(.wide).month().day()))
                .font(AppFont.body).foregroundStyle(.secondary)
            Chart(week) { day in
                BarMark(x: .value("Day", day.date, unit: .day),
                        y: .value(unit.title, Double(day.count) / Double(unit.scale)))
                    .foregroundStyle(ButtonBlue.filled)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.narrow))
                }
            }
            .frame(height: 120)
            .accessibilityLabel("Seven days")
            .accessibilityValue(week.map { "\($0.date.formatted(.dateTime.weekday(.wide))) \(unit.label($0.count))" }
                .joined(separator: ", "))
        }
        .padding(16)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trend-\(unit.rawValue)")
    }
}
