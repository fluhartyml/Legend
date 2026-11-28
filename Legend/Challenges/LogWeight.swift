//
//  LogWeight.swift
//  Legend
//
//  Home → Log Weight (iPhone and iPad): type today's weight and it's saved to Apple Health; your last one shows.
//
//  REM: amber 174 (Rep Crew Home #3 "Log Weight only"; the profile card left Home, his word: "the crew members card shouldnt
//  REM: even be on the home tab because that is the profile tab"). Rep Crew saves the weight to Health (BodyStats.swift).
//  REM: Pounds or kilograms follow the device's measurement setting. Nothing is kept in Legend; Health holds it.
//

#if os(iOS)
import HealthKit
import SwiftUI

struct LogWeightScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""
    @State private var last: (value: Double, date: Date)?
    @State private var note: String?
    @State private var saving = false

    private var unit: HKUnit { Locale.current.measurementSystem == .metric ? .gramUnit(with: .kilo) : .pound() }
    private var unitName: String { Locale.current.measurementSystem == .metric ? "kg" : "lb" }

    var body: some View {
        Form {
            Section {
                TextField("Weight in \(unitName)", text: $typed).keyboardType(.decimalPad).font(AppFont.title)
                    .accessibilityIdentifier("weightField")
                Button { Task { await save() } } label: {
                    Label("Save to Health", systemImage: "heart.fill").font(AppFont.bodyBold)
                }
                .disabled(saving || Double(typed.replacingOccurrences(of: ",", with: ".")) == nil)
            } footer: {
                if let last {
                    Text("Last: \(last.value.formatted(.number.precision(.fractionLength(0...1)))) \(unitName), \(last.date.formatted(date: .abbreviated, time: .omitted)).")
                        .font(AppFont.body)
                }
            }
            if let note { Section { Text(note).font(AppFont.body) } }
            // REM: amber 242: the weight chart under the form; redrawn after each save.
            WeightTrendView(inSheet: true).id(last?.date)
        }
        .navigationTitle("Log Weight")
        .task { await loadLast() }
    }

    private func loadLast() async {
        await HealthSets.ask()
        let descriptor = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(.bodyMass))],
                                                 sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
        if let sample = try? await descriptor.result(for: HealthSets.store).first {
            last = (sample.quantity.doubleValue(for: unit), sample.endDate)
        }
    }

    private func save() async {
        guard let value = Double(typed.replacingOccurrences(of: ",", with: ".")), value > 0 else { return }
        saving = true
        await HealthSets.ask()
        let type = HKQuantityType(.bodyMass)
        guard HealthSets.store.authorizationStatus(for: type) == .sharingAuthorized else {
            note = "Saving weight to Health is off. Open the Health app, tap your picture, then Apps, then \(Client.appName), and turn on Weight."
            saving = false
            return
        }
        let sample = HKQuantitySample(type: type, quantity: HKQuantity(unit: unit, doubleValue: value), start: .now, end: .now)
        do {
            try await HealthSets.store.save(sample)
            last = (value, .now)
            typed = ""
            // REM: his word 2026-11-14: a weigh-in earns 5 points, once a day (Rewards.weighInDays).
            Rewards.noteWeighIn()
            note = "Saved to Health."
        } catch {
            note = "It couldn't be saved to Health. Try again."
        }
        saving = false
    }
}
/// Home's Log Weight row, with your newest weight and when: "182 lb · Today".
/// REM: amber 241 (checklist #31, Rep Crew ce010c2), his "yes add it", 2026-10-25: the row shows your current weight.
/// REM: Never asks Health; if Legend may not read weight, the row just has no number.
struct LogWeightRow: View {
    @State private var latest: (kilograms: Double, date: Date)?

    var body: some View {
        HStack {
            MenuRow(title: "Log Weight", icon: "scalemass.fill")
            if let latest {
                Text(BodyStat.weight.text(latest.kilograms) + " · " + Self.dayText(latest.date))
                    .font(AppFont.body).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
        .onAppear { Task { await load() } }
    }

    private func load() async {
        guard HealthSets.available else { return }
        let descriptor = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(.bodyMass))],
                                                 sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
        if let sample = try? await descriptor.result(for: HealthSets.store).first {
            latest = (sample.quantity.doubleValue(for: .gramUnit(with: .kilo)), sample.endDate)
        }
    }

    /// "Today", "Yesterday", else "Oct 21".
    private static func dayText(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "Today" }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }
}
#endif
