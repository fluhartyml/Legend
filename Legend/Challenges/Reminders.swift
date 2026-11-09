//
//  Reminders.swift
//  Legend
//
//  Settings → Reminders: a daily reminder at a time you set, and as many more as you like.
//
//  REM: amber 032, his word 2026-11-06: "the rest are yes … please use it as a roadmap to code" — "daily reminder at a time
//  REM: you set, with more reminders addable later" (Daylio, IMG_0791). Rep Crew's part: a nudge to log today's challenge.
//  REM: Local notifications only (nothing leaves the device). Asking for notifications happens here only if setup's
//  REM: Notifications row was never answered. iPhone, iPad and Mac; the Apple TV can't show alerts.
//

#if !os(tvOS)
import SwiftUI
import UserNotifications

enum DailyReminders {
    static let key = "reminderTimes"   // minutes after midnight, joined by commas

    static func decode(_ stored: String) -> [Int] { stored.split(separator: ",").compactMap { Int($0) }.sorted() }
    static func encode(_ minutes: [Int]) -> String { Array(Set(minutes)).sorted().map(String.init).joined(separator: ",") }

    /// Replaces Legend's scheduled reminders with one repeating notification per time.
    static func schedule(_ minutes: [Int]) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("reminder-") }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard !minutes.isEmpty else { return }
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
        for minute in minutes {
            let content = UNMutableNotificationContent()
            content.title = "Today's challenge"
            content.body = "Time to log your reps."
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: minute / 60, minute: minute % 60), repeats: true)
            try? await center.add(UNNotificationRequest(identifier: "reminder-\(minute)", content: content, trigger: trigger))
        }
    }

    static func date(_ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: .now) ?? .now
    }
}

struct RemindersSection: View {
    @AppStorage(DailyReminders.key) private var stored = ""
    @State private var newTime = DailyReminders.date(8 * 60)

    var body: some View {
        let times = DailyReminders.decode(stored)
        Section {
            if times.isEmpty {
                EmptyLine("No reminders yet. Pick a time and tap Add Reminder.", icon: "bell")
            }
            ForEach(times, id: \.self) { minute in
                HStack {
                    Label(DailyReminders.date(minute).formatted(date: .omitted, time: .shortened), systemImage: "bell.fill")
                        .font(AppFont.body)
                    Spacer()
                    Button(role: .destructive) { update(times.filter { $0 != minute }) } label: {
                        Text("Remove").font(AppFont.body)
                    }
                    .buttonStyle(.borderless)
                }
            }
            DatePicker("Time", selection: $newTime, displayedComponents: .hourAndMinute).font(AppFont.body)
            Button {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: newTime)
                update(times + [(parts.hour ?? 0) * 60 + (parts.minute ?? 0)])
            } label: {
                Label("Add Reminder", systemImage: "plus.circle.fill").font(AppFont.bodyBold)
            }
            .accessibilityIdentifier("addReminder")
        } header: {
            Text("Reminders").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            Text("A notification every day at each time, on this device.").font(AppFont.body)
        }
        .task { await DailyReminders.schedule(times) }
    }

    private func update(_ minutes: [Int]) {
        stored = DailyReminders.encode(minutes)
        let next = DailyReminders.decode(stored)
        Task { await DailyReminders.schedule(next) }
    }
}
#endif
