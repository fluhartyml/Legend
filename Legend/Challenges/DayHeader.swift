//
//  DayHeader.swift
//  Legend
//
//  The day-by-day header at the top of Challenges: "Today, Sun 11/8" with back and forward arrows, and a row of seven
//  small day rings. Each ring fills toward that day's goals; tap a ring to show that day. The card stack below
//  (TrendCards) shows the chosen day's numbers.
//
//  REM: amber 007 / 007.1, his word 2026-11-06: "both apps" — "Today, Fri 11/6" with back and forward arrows and a row of
//  REM: seven small day rings (ActivityTracker, IMG_0778). Rep Crew's part: "each ring fills toward that day's rep or
//  REM: calorie goal." Legend has no calories yet (line 226), so a ring is the share of that day's daily goals met,
//  REM: across every challenge running that day (each exercise counts up to its goal, so one big day can't fill it alone).
//  REM: (Was: "You can't go past today" — Claude's call, not his.) ⛔ 2026-11-28 09:5x HIS WORD (8.1 shakedown): "you must make
//  REM: challenges in future days, this is not primarily a logger for past sessions" — forward goes into future days
//  REM: (up to a year), and New Challenge starts on the day you're looking at. Reps still log only on the real day.
//

import SwiftUI

enum DayProgress {
    /// 0…1: how much of that day's daily goals were met, across the challenges running that day. Nil when none ran.
    static func fraction(on day: Date, in challenges: [Challenge]) -> Double? {
        let goals = challenges.filter { $0.dayNumber(on: day) != nil }.flatMap(\.allGoals).filter { $0.dailyTarget > 0 }
        guard !goals.isEmpty else { return nil }
        let sum = goals.reduce(0.0) { $0 + min(Double($1.total(on: day)) / Double($1.dailyTarget), 1) }
        return sum / Double(goals.count)
    }
}

struct DayHeader: View {
    let challenges: [Challenge]
    @Binding var day: Date

    private var cal: Calendar { .current }
    private var today: Date { cal.startOfDay(for: .now) }
    private var isToday: Bool { cal.isDate(day, inSameDayAs: today) }
    /// The furthest ahead you can look: a year, the longest a challenge can run.
    private var lastDay: Date { cal.date(byAdding: .day, value: 365, to: today) ?? today }
    private var atLimit: Bool { day >= lastDay }

    /// The seven days ending on the chosen day's week: the chosen day and the six before it, or up to today.
    private var week: [Date] {
        (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: day) }
    }

    private var title: String {
        let date = day.formatted(.dateTime.weekday(.abbreviated).month(.defaultDigits).day())
        if isToday { return "Today, \(date)" }
        if let yesterday = cal.date(byAdding: .day, value: -1, to: today), cal.isDate(day, inSameDayAs: yesterday) {
            return "Yesterday, \(date)"
        }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: today), cal.isDate(day, inSameDayAs: tomorrow) {
            return "Tomorrow, \(date)"
        }
        return date
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button { move(-1) } label: { Image(systemName: "chevron.left").font(AppFont.heading) }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Previous day")
                Spacer()
                Text(title).font(AppFont.heading).accessibilityIdentifier("dayTitle")
                Spacer()
                Button { move(1) } label: { Image(systemName: "chevron.right").font(AppFont.heading) }
                    .buttonStyle(.borderless)
                    .disabled(atLimit)
                    .accessibilityLabel("Next day")
            }
            HStack(spacing: 0) {
                ForEach(week, id: \.self) { date in
                    Button { day = date } label: { ring(date) }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func ring(_ date: Date) -> some View {
        let fraction = DayProgress.fraction(on: date, in: challenges)
        let chosen = cal.isDate(date, inSameDayAs: day)
        return VStack(spacing: 4) {
            Text(date.formatted(.dateTime.weekday(.narrow))).font(AppFont.body)
                .fontWeight(chosen ? .bold : .regular)
            ZStack {
                Circle().stroke(Color.secondary.opacity(0.3), lineWidth: 5)
                Circle().trim(from: 0, to: fraction ?? 0)
                    .stroke(fraction == 1 ? Color.green : ButtonBlue.filled, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 30, height: 30)
            .padding(3)
            .overlay(Circle().stroke(chosen ? Color.primary : .clear, lineWidth: 2))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).month().day()))
        .accessibilityValue(fraction.map { "\(Int(($0 * 100).rounded())) percent of goals" } ?? "No challenge that day")
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func move(_ days: Int) {
        guard let next = cal.date(byAdding: .day, value: days, to: day), next <= lastDay else { return }
        day = next
    }
}
