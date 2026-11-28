//
//  HealthCards.swift
//  Legend
//
//  Apple Health cards in the Challenges card stack (iPhone and iPad): Exercise Minutes, Flights Climbed and VO₂ max,
//  each with the same Days / Weeks / Months / Years chart, dashed average line and percent change as the other cards.
//
//  REM: amber 001.6 / 001.6.1, his word 2026-11-06: "yes add all four" — Rep Crew adds Exercise Minutes, Flights Climbed
//  REM: and VO₂ max, "each is a card on the 005 Home with the 020 period charts, asked for ... in one Apple pop-up."
//  REM: Moved after 020 at his yes 2026-11-08. They're asked for in the same one Health pop-up as saving sets
//  REM: (HealthSets.readTypes); Apple asks again only for types it hasn't asked about. Apple never says whether reading
//  REM: was allowed, so a card with nothing to show says where to turn it on instead of showing zeros.
//  REM: Years: the last five years (Health keeps no "first record" an app can cheaply ask for).
//  REM: Workout Routes (001.6.2) are their own line with the route map (025).
//  REM: Amber 024 / 024.1, his word 2026-11-06: "yes rep crew only" — "imports your past workouts from Apple Health at first
//  REM: launch, so charts and streaks start full." Claude's call (his "dont wait on me", 11-08): Legend READS the history
//  REM: from Health rather than copying it in, so it's all there from the first launch, never duplicated, and stays
//  REM: Health's. The Workouts card counts them per period; Your Workouts lists them with routes.
//

#if os(iOS)
import Charts
import HealthKit
import SwiftUI

enum HealthCardKind: String, CaseIterable, Identifiable {
    case workouts, exerciseMinutes, flightsClimbed, vo2Max
    var id: String { rawValue }

    var title: String {
        switch self {
        case .workouts: "Workouts"
        case .exerciseMinutes: "Exercise Minutes"
        case .flightsClimbed: "Flights Climbed"
        case .vo2Max: "VO₂ max"
        }
    }
    var type: HKQuantityType {
        switch self {
        case .workouts, .exerciseMinutes: HKQuantityType(.appleExerciseTime)   // workouts load by count, below
        case .flightsClimbed: HKQuantityType(.flightsClimbed)
        case .vo2Max: HKQuantityType(.vo2Max)
        }
    }
    var unit: HKUnit {
        switch self {
        case .workouts, .exerciseMinutes: .minute()
        case .flightsClimbed: .count()
        case .vo2Max: HKUnit(from: "ml/kg*min")
        }
    }
    /// VO₂ max is a reading, so a period shows its average; the others add up.
    var isAverage: Bool { self == .vo2Max }

    func text(_ value: Double) -> String {
        isAverage ? value.formatted(.number.precision(.fractionLength(1))) : Int(value.rounded()).formatted()
    }
}

struct HealthCards: View {
    let day: Date

    var body: some View {
        if HealthSets.available {
            ForEach(HealthCardKind.allCases) { kind in
                HealthCard(kind: kind, day: day)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            }
        }
    }
}

private struct HealthCard: View {
    let kind: HealthCardKind
    let day: Date
    @AppStorage("trendPeriod") private var periodName = TrendPeriod.days.rawValue
    private var period: TrendPeriod { TrendPeriod(rawValue: periodName) ?? .days }

    private struct Bar: Identifiable {
        let start: Date
        let value: Double
        var id: Date { start }
    }
    @State private var bars: [Bar] = []
    @State private var loaded = false

    var body: some View {
        let values = bars.map(\.value)
        let shown = bars.filter { $0.value > 0 }
        let average = shown.isEmpty ? 0 : shown.map(\.value).reduce(0, +) / Double(shown.count)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Label(kind.title, systemImage: "heart.fill").font(AppFont.heading)
                Spacer()
                // REM: his "yes fix 1 through 4" (2026-11-28, bug 4): VO₂ max showed "0.0" beside "Nothing from Health
                // REM: yet". No number until Health has given us one; a reading-type card with no reading this period says so.
                if loaded && !shown.isEmpty {
                    if kind.isAverage && (bars.last?.value ?? 0) == 0 {
                        Text("No reading").font(AppFont.body).foregroundStyle(.secondary)
                    } else {
                        Text(kind.text(bars.last?.value ?? 0)).font(AppFont.title).monospacedDigit()
                    }
                }
            }
            HStack {
                // REM: bug 3: was always period.current ("Today"); now the viewed day, same as Reps and Minutes.
                Text(period.caption(for: day))
                Spacer()
                if let change = TrendPeriod.change(values) { Text(change).monospacedDigit() }
            }
            .font(AppFont.body).foregroundStyle(.secondary)
            Picker("Period", selection: $periodName) {
                ForEach(TrendPeriod.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if loaded && shown.isEmpty {
                EmptyLine("Nothing from Health yet. If you have some, open the Health app, tap your picture, then Apps, then \(Client.appName), and turn on \(kind.title).", icon: "heart.text.square")
            } else {
                Chart {
                    ForEach(bars) { bar in
                        BarMark(x: .value("When", bar.start, unit: period.component), y: .value(kind.title, bar.value))
                            .foregroundStyle(ButtonBlue.filled)
                    }
                    if average > 0 {
                        RuleMark(y: .value("Average", average))
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: [6, 4]))
                            .foregroundStyle(Color.secondary)
                    }
                }
                .chartXScale(domain: period.domain(bars.map(\.start)) ?? day...day)
                .chartXAxis {
                    AxisMarks(values: bars.map(\.start)) { _ in AxisValueLabel(format: period.axisLabel, centered: true) }
                }
                .frame(height: 140)
                .accessibilityLabel("\(kind.title), \(period.title)")
                .accessibilityValue("Average \(kind.text(average)). "
                                    + bars.map { "\($0.start.formatted(period.axisLabel)) \(kind.text($0.value))" }.joined(separator: ", "))
            }
        }
        .padding(16)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("health-\(kind.rawValue)")
        .task(id: "\(periodName)-\(day.timeIntervalSince1970)") { await load() }
    }

    private func load() async {
        // Asks only if Apple hasn't asked about these types yet; after setup's Health answer, that's one new pop-up.
        if HealthSets.savingStatus != .notDetermined { await HealthSets.ask() }
        var next: [Bar] = []
        for span in period.spans(endingAt: day, years: 5) {
            if kind == .workouts {
                // REM: amber 024: your past workouts, read straight from Health, so the chart starts full.
                let window = HKQuery.predicateForSamples(withStart: span.start, end: span.end)
                let found = (try? await HKSampleQueryDescriptor(predicates: [.workout(window)], sortDescriptors: []).result(for: HealthSets.store)) ?? []
                next.append(Bar(start: span.start, value: Double(found.count)))
                continue
            }
            let predicate = HKQuery.predicateForSamples(withStart: span.start, end: span.end)
            let options: HKStatisticsOptions = kind.isAverage ? .discreteAverage : .cumulativeSum
            let query = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: kind.type, predicate: predicate), options: options)
            let stats = try? await query.result(for: HealthSets.store)
            let quantity = kind.isAverage ? stats?.averageQuantity() : stats?.sumQuantity()
            next.append(Bar(start: span.start, value: quantity?.doubleValue(for: kind.unit) ?? 0))
        }
        bars = next
        loaded = true
    }
}
#endif
