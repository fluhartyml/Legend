//
//  DaySets.swift
//  Legend
//
//  A challenge → Sets by Day → one day → each set with its time, length, and heart rate.
//
//  REM: amber 239 (checklist #29, Rep Crew 3584b7c). His word, 2026-10-25: "yes add heart rate per set". Average and peak
//  REM: heart rate from Health for the set's own start and end, so it exists only when a Watch was worn. Shown on this
//  REM: device only; never sent anywhere. Rep Crew opened it from its day rows; Legend's challenge page has no day list,
//  REM: so Sets by Day lists the days.
//  REM: The other half of Rep Crew's commit — "Share Minutes and Calories with Your Crew", off by default — has nothing to
//  REM: switch in Legend: Legend's boards carry reps only (Health minutes/calories on the board are line 238, which waits
//  REM: for the move back to Rep Crew). The switch comes with it.
//  REM: A set's length is startedAt → loggedAt (Start Routine, 219). Water from Health (227) marks startedAt as
//  REM: .distantPast; that isn't a timed set.
//

import SwiftUI
#if os(iOS)
import HealthKit
#endif

enum SetHeartRate {
    /// Average and peak beats per minute during the set, or nil when Health has none (or there's no Health here).
    static func read(start: Date, end: Date) async -> (average: Int, peak: Int)? {
        #if os(iOS)
        guard HealthSets.available, end > start else { return nil }
        let samples = HKQuery.predicateForSamples(withStart: start, end: end)
        let descriptor = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(.heartRate), predicate: samples),
                                                     options: [.discreteAverage, .discreteMax])
        let bpm = HKUnit.count().unitDivided(by: .minute())
        guard let stats = try? await descriptor.result(for: HealthSets.store),
              let average = stats.averageQuantity()?.doubleValue(for: bpm),
              let peak = stats.maximumQuantity()?.doubleValue(for: bpm) else { return nil }
        return (Int(average.rounded()), Int(peak.rounded()))
        #else
        return nil
        #endif
    }
}

extension RepEntry {
    /// How long the set ran, when it was timed.
    var timedSeconds: TimeInterval? {
        guard let startedAt, startedAt > .distantPast, loggedAt > startedAt else { return nil }
        return loggedAt.timeIntervalSince(startedAt)
    }
}

/// Every day of the challenge so far, newest first.
struct DaysList: View {
    let challenge: Challenge

    private var days: [Date] {
        let cal = Calendar.current
        let end = min(cal.startOfDay(for: .now), challenge.lastDay)
        var days: [Date] = []
        var day = challenge.startDate
        while day <= end {
            days.append(day)
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return days.reversed()
    }

    var body: some View {
        List {
            if days.isEmpty { EmptyLine("No days yet.", icon: "calendar") }
            ForEach(days, id: \.self) { day in
                NavigationLink { DaySetsView(challenge: challenge, day: day) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(DaySetsView.title(day)).font(AppFont.body)
                            // REM: amber 243: that day's sets, amounts and timed minutes (DailyStats.swift).
                            if let stats = challenge.statsText(on: day) {
                                Text(stats).font(AppFont.body).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if challenge.isComplete(on: day) {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("Done")
                        }
                    }
                }
            }
        }
        .navigationTitle("Sets by Day")
    }
}

/// One day's sets, each with its time, length and heart rate.
struct DaySetsView: View {
    let challenge: Challenge
    let day: Date

    private var entries: [RepEntry] {
        challenge.allGoals.flatMap(\.allEntries)
            .filter { Calendar.current.isDate($0.loggedAt, inSameDayAs: day) }
            .sorted { $0.loggedAt < $1.loggedAt }
    }

    static func title(_ day: Date) -> String {
        Calendar.current.isDateInToday(day) ? "Today" : day.formatted(.dateTime.weekday(.wide).month().day())
    }

    var body: some View {
        List {
            Section {
                if entries.isEmpty { EmptyLine("Nothing logged this day.", icon: "figure.strengthtraining.traditional") }
                ForEach(entries) { SetRow(entry: $0) }
            } header: {
                Text("Sets").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                #if os(iOS)
                Text("Heart rate shows for sets timed with Start Routine while wearing Apple Watch. It stays on this device.")
                    .font(AppFont.body)
                #endif
            }
        }
        .navigationTitle(Self.title(day))
    }
}

private struct SetRow: View {
    let entry: RepEntry
    @State private var heart: (average: Int, peak: Int)?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(entry.goal?.name ?? "Exercise").font(AppFont.bodyBold)
                Spacer()
                Text(entry.goal.map { $0.unit.label(entry.count) } ?? "\(entry.count)").font(AppFont.bodyBold).monospacedDigit()
            }
            Text(detail).font(AppFont.body).foregroundStyle(.secondary)
            if let heart {
                Label("Average \(heart.average) bpm · peak \(heart.peak) bpm", systemImage: "heart.fill").font(AppFont.body)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .task(id: entry.persistentModelID) {
            guard let seconds = entry.timedSeconds, let start = entry.startedAt else { return }
            heart = await SetHeartRate.read(start: start, end: start.addingTimeInterval(seconds))
        }
    }

    /// "9:41 AM · 4 min", or "9:41 AM · added" for amounts logged without a timer.
    private var detail: String {
        let time = entry.loggedAt.formatted(date: .omitted, time: .shortened)
        guard let seconds = entry.timedSeconds else { return "\(time) · added" }
        let minutes = Int((seconds / 60).rounded())
        return "\(time) · " + (minutes < 1 ? "\(Int(seconds)) sec" : "\(minutes) min")
    }
}
