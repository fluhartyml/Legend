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
//  REM: challenge counts it.
//  REM: amber 020 / 020.1, his word 2026-11-06 ("both apps DNA Media works"): Days, Weeks, Months and Years on each card,
//  REM: with a dashed average line and a percent change ("↓86%"); Years goes back to the first record (IMG_0784–0785).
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

/// Amber 020: the period each card shows. Kept between launches (one choice for every card).
enum TrendPeriod: String, CaseIterable, Identifiable {
    case days, weeks, months, years
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var component: Calendar.Component {
        switch self { case .days: .day; case .weeks: .weekOfYear; case .months: .month; case .years: .year }
    }
    /// How many bars, back from the chosen day. Years go back to the first record.
    var bars: Int { switch self { case .days: 7; case .weeks: 8; case .months: 12; case .years: 0 } }
    /// "Today" / "This week" / "This month" / "This year" for the number on the right.
    var current: String { switch self { case .days: "Today"; case .weeks: "This week"; case .months: "This month"; case .years: "This year" } }

    /// What the number on the right covers for the day the header chose: "Today", "Tomorrow", "Wednesday, Dec 3",
    /// "This week", "Week of Dec 1", "December 2026".
    // REM: his "yes fix 1 through 4" (2026-11-28, his 268 AirDrops, bug 3): the Health cards said "Today" while Reps and
    // REM: Minutes followed the viewed day. Every card now takes its caption from here, so they always agree.
    func caption(for day: Date) -> String {
        let cal = Calendar.current
        switch self {
        case .days:
            if cal.isDateInToday(day) { return "Today" }
            if cal.isDateInYesterday(day) { return "Yesterday" }
            if cal.isDateInTomorrow(day) { return "Tomorrow" }
            return day.formatted(.dateTime.weekday(.wide).month().day())
        case .weeks:
            if cal.isDate(day, equalTo: .now, toGranularity: .weekOfYear) { return current }
            let start = cal.dateInterval(of: .weekOfYear, for: day)?.start ?? day
            return "Week of " + start.formatted(.dateTime.month().day())
        case .months:
            if cal.isDate(day, equalTo: .now, toGranularity: .month) { return current }
            return day.formatted(.dateTime.month(.wide).year())
        case .years:
            if cal.isDate(day, equalTo: .now, toGranularity: .year) { return current }
            return day.formatted(.dateTime.year())
        }
    }

    /// The whole span the bars cover, first bar's start to the end of the last one. Given to the chart as its x domain.
    // REM: bug 2 (his 268 AirDrops): with every bar at zero, Charts picked its own x range and bunched the weekday letters
    // REM: at the right. A fixed domain keeps one evenly spaced slot per bar, empty or not.
    func domain(_ starts: [Date]) -> ClosedRange<Date>? {
        guard let first = starts.first, let last = starts.last,
              let end = Calendar.current.date(byAdding: component, value: 1, to: last) else { return nil }
        return first...end
    }

    /// The periods to chart, oldest first, ending with the one that holds `day`. `years` = how many years back for .years.
    func spans(endingAt day: Date, years: Int) -> [DateInterval] {
        let cal = Calendar.current
        guard let last = cal.dateInterval(of: component, for: day)?.start else { return [] }
        let count = self == .years ? max(years, 1) : bars
        return (0..<count).reversed().compactMap { back in
            guard let start = cal.date(byAdding: component, value: -back, to: last),
                  let end = cal.date(byAdding: component, value: 1, to: start) else { return nil }
            return DateInterval(start: start, end: end)
        }
    }

    var axisLabel: Date.FormatStyle {
        switch self {
        case .days: .dateTime.weekday(.narrow)
        case .weeks: .dateTime.month(.defaultDigits).day()
        case .months: .dateTime.month(.narrow)
        case .years: .dateTime.year(.twoDigits)
        }
    }

    /// "↑12%" or "↓86%": the last value against the one before. Nil when there's nothing to compare with.
    static func change(_ values: [Double]) -> String? {
        guard values.count >= 2, values[values.count - 2] > 0 else { return nil }
        let percent = Int(((values[values.count - 1] - values[values.count - 2]) / values[values.count - 2] * 100).rounded())
        return percent == 0 ? "Same as before" : "\(percent > 0 ? "↑" : "↓")\(abs(percent))%"
    }
}

private struct TrendCard: View {
    let unit: ExerciseUnit
    let day: Date
    let entries: [RepEntry]
    // REM: feedback_every_setting_and_state_persists_across_launches.
    @AppStorage("trendPeriod") private var periodName = TrendPeriod.days.rawValue
    private var period: TrendPeriod { TrendPeriod(rawValue: periodName) ?? .days }

    private struct Bar: Identifiable {
        let start: Date
        let count: Int
        var id: Date { start }
    }

    /// One bar per period, oldest first, ending with the period that holds the chosen day.
    private var bars: [Bar] {
        let cal = Calendar.current
        guard let last = cal.dateInterval(of: period.component, for: day)?.start else { return [] }
        var count = period.bars
        if period == .years {
            let first = entries.map(\.loggedAt).min() ?? day
            let years = cal.dateComponents([.year], from: cal.dateInterval(of: .year, for: first)?.start ?? last, to: last).year ?? 0
            count = max(years + 1, 1)
        }
        return (0..<count).reversed().compactMap { back in
            guard let start = cal.date(byAdding: period.component, value: -back, to: last),
                  let end = cal.date(byAdding: period.component, value: 1, to: start) else { return nil }
            let total = entries.filter { $0.loggedAt >= start && $0.loggedAt < end }.reduce(0) { $0 + $1.count }
            return Bar(start: start, count: total)
        }
    }

    /// "↑12%" or "↓86%": this period against the one before. Nil when there's nothing to compare with.
    private func change(_ bars: [Bar]) -> String? {
        guard bars.count >= 2 else { return nil }
        let now = Double(bars[bars.count - 1].count), before = Double(bars[bars.count - 2].count)
        guard before > 0 else { return nil }
        let percent = Int(((now - before) / before * 100).rounded())
        return percent == 0 ? "Same as before" : "\(percent > 0 ? "↑" : "↓")\(abs(percent))%"
    }

    private var label: Date.FormatStyle {
        switch period {
        case .days: .dateTime.weekday(.narrow)
        case .weeks: .dateTime.month(.defaultDigits).day()
        case .months: .dateTime.month(.narrow)
        case .years: .dateTime.year(.twoDigits)
        }
    }

    var body: some View {
        let bars = bars
        let current = bars.last?.count ?? 0
        let average = bars.isEmpty ? 0 : Double(bars.reduce(0) { $0 + $1.count }) / Double(bars.count) / Double(unit.scale)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(unit.title).font(AppFont.heading)
                Spacer()
                Text(unit.amount(current)).font(AppFont.title).monospacedDigit()
            }
            HStack {
                Text(period.caption(for: day))
                Spacer()
                if let change = change(bars) { Text(change).monospacedDigit() }
            }
            .font(AppFont.body).foregroundStyle(.secondary)
            Picker("Period", selection: $periodName) {
                ForEach(TrendPeriod.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            // REM: bug 2: an all-empty chart said nothing. Like the Health cards, it now says so in Apple's empty state.
            if bars.allSatisfy({ $0.count == 0 }) {
                EmptyLine("No \(unit.title.lowercased()) logged in these \(period.title.lowercased()) yet. Log a set on a challenge and it shows here.", icon: "chart.bar")
            } else {
            Chart {
                ForEach(bars) { bar in
                    BarMark(x: .value("When", bar.start, unit: period.component),
                            y: .value(unit.title, Double(bar.count) / Double(unit.scale)))
                        .foregroundStyle(ButtonBlue.filled)
                }
                // REM: amber 020: the dashed average line.
                if average > 0 {
                    RuleMark(y: .value("Average", average))
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        .foregroundStyle(Color.secondary)
                }
            }
            .chartXScale(domain: period.domain(bars.map(\.start)) ?? day...day)
            .chartXAxis {
                AxisMarks(values: bars.map(\.start)) { _ in
                    AxisValueLabel(format: label, centered: true)
                }
            }
            .frame(height: 140)
            .accessibilityLabel("\(period.title) chart")
            .accessibilityValue("Average \(unit.amount(Int((average * Double(unit.scale)).rounded()))). "
                                + bars.map { "\($0.start.formatted(label)) \(unit.label($0.count))" }.joined(separator: ", "))
            }
        }
        .padding(16)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trend-\(unit.rawValue)")
    }
}

/// Amber 021 / 021.1, his word 2026-11-06: "our apps are supposed to be 'one stop shops'" — "By hour of day: a 0–24 chart
/// of when it happens, with the busiest hour starred" (ActivityTracker, IMG_0783). Rep Crew's part: when you work out.
/// Counts the sets you logged in each hour, across every challenge, all time.
struct HourOfDayCard: View {
    let challenges: [Challenge]

    private struct Hour: Identifiable {
        let hour: Int
        let sets: Int
        var id: Int { hour }
    }

    var body: some View {
        let entries = challenges.flatMap(\.allGoals).flatMap(\.allEntries)
        let cal = Calendar.current
        let hours = (0..<24).map { h in Hour(hour: h, sets: entries.filter { cal.component(.hour, from: $0.loggedAt) == h }.count) }
        let busiest = hours.max { $0.sets < $1.sets }
        if let busiest, busiest.sets > 0 {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("By Hour of Day").font(AppFont.heading)
                    Spacer()
                    Label(hourName(busiest.hour), systemImage: "star.fill").font(AppFont.bodyBold).monospacedDigit()
                }
                Text("When you log your sets. The star is your busiest hour.").font(AppFont.body).foregroundStyle(.secondary)
                Chart(hours) { h in
                    BarMark(x: .value("Hour", h.hour), y: .value("Sets", h.sets))
                        .foregroundStyle(h.hour == busiest.hour ? Color.yellow : ButtonBlue.filled)
                        .annotation(position: .top) {
                            if h.hour == busiest.hour { Image(systemName: "star.fill").foregroundStyle(.yellow).accessibilityHidden(true) }
                        }
                }
                .chartXScale(domain: 0...23)
                .chartXAxis { AxisMarks(values: [0, 6, 12, 18, 23]) { v in AxisValueLabel { Text(hourName(v.as(Int.self) ?? 0)) } } }
                .frame(height: 140)
                .accessibilityLabel("Sets by hour of day")
                .accessibilityValue("Busiest hour \(hourName(busiest.hour)), \(busiest.sets) sets")
            }
            .padding(16)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hourOfDay")
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
        }
    }

    /// "6 AM", "12 PM" in the device's own clock style.
    private func hourName(_ hour: Int) -> String {
        let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now
        return date.formatted(.dateTime.hour())
    }
}

/// Amber 022 / 022.2, his word 2026-11-06: "yes for both apps" — a monthly challenge ring, "Hit your target 15 times in
/// November", counting DAYS, not reps: days you completed at least one challenge ("doing the challenges on a regular and
/// consistent basis is a tracked habit"). Target: last month's count + 1, the first month 12 (Claude's pick he agreed to),
/// changeable in Settings → Exercises (0 there means "suggest it for me"). Exercises is Mac/iPhone/iPad; Apple TV uses the suggestion.
enum MonthlyRing {
    static let goalKey = "monthlyDaysGoal"

    static func daysDone(in month: DateInterval, _ challenges: [Challenge]) -> Int {
        let cal = Calendar.current
        var day = month.start, count = 0
        while day < month.end && day <= .now {
            if challenges.contains(where: { $0.dayNumber(on: day) != nil && $0.isComplete(on: day) }) { count += 1 }
            day = cal.date(byAdding: .day, value: 1, to: day) ?? month.end
        }
        return count
    }

    /// The suggested target for the month holding `date`: the month before's count + 1, or 12 when it had none.
    static func suggested(_ challenges: [Challenge], for date: Date = .now) -> Int {
        let cal = Calendar.current
        guard let thisMonth = cal.dateInterval(of: .month, for: date),
              let lastStart = cal.date(byAdding: .month, value: -1, to: thisMonth.start),
              let lastMonth = cal.dateInterval(of: .month, for: lastStart) else { return 12 }
        let last = daysDone(in: lastMonth, challenges)
        return last == 0 ? 12 : min(last + 1, cal.range(of: .day, in: .month, for: date)?.count ?? 31)
    }
}

struct MonthlyRingCard: View {
    let challenges: [Challenge]
    /// The day the header chose. The ring shows that day's month.
    // REM: his "yes fix 1 through 4" (2026-11-28, bug 1): viewing Dec 3 still said "12 days in November" because the card
    // REM: was tied to .now. It now follows the header like every other card.
    var day: Date = .now
    @AppStorage(MonthlyRing.goalKey) private var setGoal = 0

    var body: some View {
        let cal = Calendar.current
        let month = cal.dateInterval(of: .month, for: day) ?? DateInterval(start: day, duration: 1)
        let done = MonthlyRing.daysDone(in: month, challenges)
        let goal = setGoal > 0 ? setGoal : MonthlyRing.suggested(challenges, for: day)
        let monthName = cal.isDate(day, equalTo: .now, toGranularity: .year)
            ? day.formatted(.dateTime.month(.wide)) : day.formatted(.dateTime.month(.wide).year())
        let isOver = month.end <= .now
        HStack(spacing: 20) {
            // REM: his "yes fix 1 through 5" (HIG survey item 2): Apple's Gauge replaces the hand-drawn ring. tvOS has no
            // REM: Gauge, so it gets Apple's ProgressView bar with the count.
            #if os(tvOS)
            ProgressView(value: min(Double(done) / Double(max(goal, 1)), 1)) {
                Text("\(done)/\(goal)").font(AppFont.bodyBold).monospacedDigit()
            }
            .tint(done >= goal ? Color.green : ButtonBlue.filled)
            .frame(maxWidth: 200)
            .accessibilityHidden(true)
            #else
            Gauge(value: min(Double(done) / Double(max(goal, 1)), 1)) {
                EmptyView()
            } currentValueLabel: {
                Text("\(done)/\(goal)").monospacedDigit()
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(done >= goal ? Color.green : ButtonBlue.filled)
            .accessibilityHidden(true)
            #endif
            VStack(alignment: .leading, spacing: 6) {
                Text("Monthly Challenge").font(AppFont.heading)
                Text("Complete a challenge on \(goal) days in \(monthName).").font(AppFont.body)
                Text(done >= goal ? "Done for \(monthName)." : isOver ? "\(done) of \(goal) days." : "\(goal - done) to go.")
                    .font(AppFont.body).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("monthlyRing")
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
    }
}
