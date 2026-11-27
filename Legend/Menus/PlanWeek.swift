//
//  PlanWeek.swift
//  Legend
//
//  Blueprint 2.2 / 2.3 (amber C-002, C-007): a group's workout for a specific date, and the leader's week planning.
//  REM: 2.3: "The leader's week-planning is the same schedule and plans screen (no new coaching screen). Done: the leader
//  REM: fills Monday–Friday plans from one screen." So this one screen shows the week's seven dates; workout days first-
//  REM: class, rest days marked. Stored as DayPlan records (RepCrewGroups.savePlan); Smitty's records are never written.
//

import SwiftUI

/// The leader's screen: this week or next, one row per date, each with a title and the exercises.
struct PlanWeekScreen: View {
    let conference: Conference
    let groupID: String
    @ObservedObject private var groups = RepCrewGroups.shared
    @State private var weekOffset = 0

    var body: some View {
        MenuFrame(page: "Plan the Week") {
            Section {
                Picker(selection: $weekOffset) {
                    Text("This Week").tag(0)
                    Text("Next Week").tag(1)
                } label: {
                    Text("Week").font(AppFont.bodyBold)
                }
                .pickerStyle(.segmented)
            }
            ForEach(1...7, id: \.self) { weekday in
                DayPlanEditor(groupID: groupID, date: RepCrewGroups.date(weekday: weekday, weekOffset: weekOffset),
                              works: groups.schedule(groupID).contains(weekday))
                    .id("\(weekOffset)-\(weekday)")
            }
        }
        .tint(conference.themeChoice.color)
    }
}

/// One date: its title and exercises, saved with Save. A rest day can still get a plan if the leader wants one.
private struct DayPlanEditor: View {
    let groupID: String
    let date: Date
    let works: Bool
    @ObservedObject private var groups = RepCrewGroups.shared
    @State private var draft = RepCrewGroups.DayPlan()
    @State private var loaded = false
    @State private var working = false
    @State private var note: String?

    private var saved: RepCrewGroups.DayPlan { groups.plan(groupID, on: date) ?? RepCrewGroups.DayPlan() }

    var body: some View {
        Section {
            TextField("Title, like Leg Day", text: $draft.title).font(AppFont.body)
            TextField("Exercises, like 3 rounds: 20 squats, 10 lunges", text: $draft.exercises, axis: .vertical)
                .font(AppFont.body).lineLimit(2...6)
            Button {
                working = true
                Task {
                    defer { working = false }
                    do { try await groups.savePlan(groupID, date: date, plan: draft); note = draft.isEmpty ? "Cleared." : "Saved." }
                    catch { note = "Couldn't save it: \(error.localizedDescription)" }
                }
            } label: {
                Label("Save", systemImage: "checkmark.circle.fill").font(AppFont.bodyBold)
            }
            .disabled(working || draft == saved)
            if let note { Text(note).font(AppFont.body).foregroundStyle(note.hasPrefix("Couldn't") ? .red : .secondary) }
        } header: {
            HStack {
                Text(date.formatted(.dateTime.weekday(.wide).month().day())).font(AppFont.bodyBold)
                Spacer()
                if !works { Label("Rest day", systemImage: "moon.zzz.fill").font(AppFont.body) }
            }
            .foregroundStyle(.primary).textCase(nil)
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            draft = saved
        }
    }
}

/// On a group's page: this week's plans, for everyone in it.
struct GroupWeekPlansSection: View {
    let groupID: String
    @ObservedObject private var groups = RepCrewGroups.shared

    var body: some View {
        let days = (1...7).map { RepCrewGroups.date(weekday: $0) }.filter { groups.plan(groupID, on: $0) != nil }
        Section {
            if days.isEmpty { EmptyLine("No workouts posted for this week.", icon: "calendar") }
            ForEach(days, id: \.self) { date in
                if let plan = groups.plan(groupID, on: date) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(date.formatted(.dateTime.weekday(.wide).month().day())).font(AppFont.body).foregroundStyle(.secondary)
                        if !plan.title.isEmpty { Text(plan.title).font(AppFont.bodyBold) }
                        if !plan.exercises.isEmpty { Text(plan.exercises).font(AppFont.body) }
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }
            }
        } header: {
            Text("This Week's Workouts").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
    }
}
