//
//  MyWeek.swift
//  Legend
//
//  Doors → My Week: seven sheets, Sunday to Saturday, that you swipe between (or tap in the strip). On each you pick
//  which of your challenges you do that day, and each shows as a card. On a challenge's page: Every day, or the
//  weekdays you pick — the same setting.
//
//  REM: amber 224 (checklist #14, Rep Crew bcd684a + b985648). Settled 2026-11-08: Rep Crew's features merge into Legend.
//  REM: Smitty's ask, 2026-10-26: "a weekly schedule like Monday Tuesday Wednesday … I don't think people need to do the
//  REM: same exercise every day." His design, same day: "sunday monday tuesday wednesday thursday friday saturday sheets
//  REM: all swipable on each weekday sheet you get to pick from some sort of picker then the challenges you chose for the
//  REM: weekday get a challenge card" · "a generic week with no dates" · "yes build it". And: "the challenge card could
//  REM: have a toggle for the crew member to toggle every day or to add it to a weekday sheet".
//  REM: Stored in Challenge.weekdays (already in Rep Crew's model and Legend's), Calendar numbers 1 (Sunday) to 7, comma-
//  REM: separated; empty = every day. Personal: your week never changes the leader's challenge or anyone else's.
//  REM: The strip at the top is there because a swipe that starts on a card could be read as a card gesture. The Mac has
//  REM: no page swipe, so it uses the strip alone.
//

import SwiftData
import SwiftUI

extension Challenge {
    /// The weekdays it's on in My Week; empty when it isn't on your week (counts every day).
    var scheduledWeekdays: Set<Int> { Set(weekdays.split(separator: ",").compactMap { Int($0) }) }

    /// True when `date` counts: it's on that weekday, or not on your week at all.
    func isScheduled(on date: Date) -> Bool {
        let days = scheduledWeekdays
        return days.isEmpty || days.contains(Calendar.current.component(.weekday, from: date))
    }

    func setScheduled(_ on: Bool, weekday: Int) {
        var days = scheduledWeekdays
        if on { days.insert(weekday) } else { days.remove(weekday) }
        weekdays = days.sorted().map(String.init).joined(separator: ",")
    }
}

struct MyWeekScreen: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Challenge.startDate) private var challenges: [Challenge]
    /// Calendar weekday shown, 1 = Sunday. Opens on today.
    @State private var weekday = Calendar.current.component(.weekday, from: .now)
    @State private var picking: PickDay?
    /// Blueprint 2.1: your groups' workout days, shown beside your own challenges (never replacing them).
    @ObservedObject private var groups = RepCrewGroups.shared
    private var myGroups: [Conference] { groups.conferences.filter { groups.mine.contains($0.repCrewGroupID ?? "") } }

    private var current: [Challenge] { challenges.filter { !$0.isFinished } }
    private var unplanned: [Challenge] { current.filter { $0.scheduledWeekdays.isEmpty } }

    var body: some View {
        VStack(spacing: 0) {
            dayStrip
            #if os(macOS)
            sheet(weekday)
            #else
            TabView(selection: $weekday) {
                ForEach(1...7, id: \.self) { day in sheet(day).tag(day) }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            #endif
        }
        .navigationTitle("My Week")
        #if !os(tvOS)
        .sheet(item: $picking) { PickChallengesView(weekday: $0.day, challenges: current) }
        #endif
    }

    private var dayStrip: some View {
        HStack(spacing: 4) {
            ForEach(1...7, id: \.self) { day in
                let isToday = day == Calendar.current.component(.weekday, from: .now)
                Button { withAnimation { weekday = day } } label: {
                    Text(Calendar.current.veryShortWeekdaySymbols[day - 1])
                        .font(isToday ? AppFont.bodyBold : AppFont.body)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Capsule().fill(day == weekday ? Color.accentColor.opacity(0.2) : .clear))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Calendar.current.weekdaySymbols[day - 1] + (isToday ? ", today" : ""))
                .accessibilityAddTraits(day == weekday ? .isSelected : [])
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    private func sheet(_ day: Int) -> some View {
        let cards = current.filter { $0.scheduledWeekdays.contains(day) }
        let name = Calendar.current.weekdaySymbols[day - 1]
        return List {
            Section {
                if cards.isEmpty {
                    if unplanned.isEmpty && !current.isEmpty {
                        Label("Rest day", systemImage: "moon.zzz.fill").font(AppFont.bodyBold)
                    } else if !current.isEmpty {
                        Text("Nothing picked for \(name). Challenges that aren't on your week still count every day.")
                            .font(AppFont.body).foregroundStyle(.secondary)
                    }
                }
                ForEach(cards) { challenge in card(challenge, day: day) }
                #if !os(tvOS)
                Button { picking = PickDay(day: day) } label: {
                    Label("Add Challenges", systemImage: "plus.circle.fill").font(AppFont.bodyBold)
                }
                .tint(ButtonBlue.text)
                .disabled(current.isEmpty)
                #endif
            } header: {
                Text(name).font(AppFont.heading).foregroundStyle(.primary).textCase(nil)
            } footer: {
                if current.isEmpty {
                    EmptyLine("Start or join a challenge first, then pick the days you do it.", icon: "calendar")
                }
            }
            // REM: blueprint 2.1 (C-002): "a member's My Week shows the group working only those days and the other days as
            // REM: rest". Your week stays personal: a group's schedule sits beside your challenges, it never changes them.
            if !myGroups.isEmpty {
                Section {
                    ForEach(myGroups) { group in
                        let groupID = group.repCrewGroupID ?? ""
                        let works = groups.schedule(groupID).contains(day)
                        VStack(alignment: .leading, spacing: 4) {
                            Label("\(group.name): \(works ? "workout day" : "rest day")",
                                  systemImage: works ? "figure.strengthtraining.traditional" : "moon.zzz.fill")
                                .font(AppFont.bodyBold)
                            // Blueprint 2.2: this week's plan for that weekday's date, when the leader posted one.
                            if let plan = groups.plan(groupID, on: RepCrewGroups.date(weekday: day)) {
                                if !plan.title.isEmpty { Text(plan.title).font(AppFont.bodyBold) }
                                if !plan.exercises.isEmpty { Text(plan.exercises).font(AppFont.body).foregroundStyle(.secondary) }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text("Your Groups").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                }
            }
        }
    }

    private func card(_ challenge: Challenge, day: Int) -> some View {
        HStack(alignment: .top) {
            NavigationLink { ChallengeDetail(challenge: challenge) } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(challenge.title).font(AppFont.bodyBold)
                    Text(challenge.sortedGoals.map { "\($0.name) \($0.unit.amount($0.dailyTarget))" }.joined(separator: " · "))
                        .font(AppFont.body).foregroundStyle(.secondary)
                    Text(challenge.dateRange).font(AppFont.body).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
            #if !os(tvOS)
            Button {
                challenge.setScheduled(false, weekday: day)
                try? context.save()
            } label: {
                Image(systemName: "minus.circle.fill").font(AppFont.heading).foregroundStyle(.red)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Take \(challenge.title) off \(Calendar.current.weekdaySymbols[day - 1])")
            #endif
        }
    }
}

private struct PickDay: Identifiable {
    let day: Int
    var id: Int { day }
}

#if !os(tvOS)
/// The picker: check the challenges you do on this weekday.
private struct PickChallengesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let weekday: Int
    let challenges: [Challenge]

    var body: some View {
        NavigationStack {
            List(challenges) { challenge in
                let isOn = challenge.scheduledWeekdays.contains(weekday)
                Button {
                    challenge.setScheduled(!isOn, weekday: weekday)
                    try? context.save()
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(challenge.title).font(AppFont.bodyBold).foregroundStyle(.primary)
                            Text(challenge.sortedGoals.map(\.name).joined(separator: ", "))
                                .font(AppFont.body).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                            .font(AppFont.heading).foregroundStyle(isOn ? Color.accentColor : .secondary)
                    }
                }
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
            .navigationTitle(Calendar.current.weekdaySymbols[weekday - 1])
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.font(AppFont.bodyBold) }
            }
        }
    }
}

/// On a challenge's page: Every day, or the weekdays you pick. Turning Every day off starts with today picked, and the
/// last day can't be unpicked, because no days at all would mean every day again.
struct MyWeekSection: View {
    @Environment(\.modelContext) private var context
    let challenge: Challenge

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { challenge.scheduledWeekdays.isEmpty }, set: { everyDay in
                challenge.weekdays = everyDay ? "" : String(Calendar.current.component(.weekday, from: .now))
                try? context.save()
            })) {
                Text("Every day").font(AppFont.bodyBold)
            }
            if !challenge.scheduledWeekdays.isEmpty {
                HStack(spacing: 4) {
                    ForEach(1...7, id: \.self) { day in
                        let isOn = challenge.scheduledWeekdays.contains(day)
                        Button {
                            guard !(isOn && challenge.scheduledWeekdays.count == 1) else { return }
                            challenge.setScheduled(!isOn, weekday: day)
                            try? context.save()
                        } label: {
                            Text(Calendar.current.veryShortWeekdaySymbols[day - 1])
                                .font(AppFont.bodyBold)
                                .foregroundStyle(isOn ? .white : .primary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(Circle().fill(isOn ? ButtonBlue.filled : Color.secondary.opacity(0.15)))
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(Calendar.current.weekdaySymbols[day - 1])
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }
        } header: {
            Text("My Week").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            Text(challenge.scheduledWeekdays.isEmpty ? "Counts every day." : "Counts only on the days you picked.")
                .font(AppFont.body)
        }
    }
}
#endif
