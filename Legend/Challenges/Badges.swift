//
//  Badges.swift
//  Legend
//
//  Challenges → Badges: a grid of badges that light up when you earn them, and a pop-up the moment you earn one.
//
//  REM: amber 023 / 023.1, his word 2026-11-06: "both apps and we could use image playground and or image producer to make
//  REM: them" — "a grid of badges that light up, with a pop-up when you earn one" (Daylio, IMG_0794–0795). Rep Crew's part:
//  REM: "first challenge, streaks, full monthly ring." His word 2026-11-08: "yes build the badges dont wait on me".
//  REM: The list (Claude's call): First Challenge, 3-, 7- and 30-day streaks, Full Monthly Ring, 100 and 1,000 reps.
//  REM: Art: each badge shows an Apple symbol until his Image Playground art goes in its slot (never stock or brand art;
//  REM: his files placed byte for byte — Skills Lab "never script an icon into an asset catalog" applies to app icons only).
//  REM: Earned badges are kept on this device and stay earned even if the challenge that earned them is deleted.
//

import SwiftUI

enum Badge: String, CaseIterable, Identifiable {
    case firstChallenge, streak3, streak7, streak30, fullMonth, reps100, reps1000
    var id: String { rawValue }

    var title: String {
        switch self {
        case .firstChallenge: "First Challenge"
        case .streak3: "3-Day Streak"
        case .streak7: "7-Day Streak"
        case .streak30: "30-Day Streak"
        case .fullMonth: "Full Monthly Ring"
        case .reps100: "100 Reps"
        case .reps1000: "1,000 Reps"
        }
    }
    var how: String {
        switch self {
        case .firstChallenge: "Make your first challenge."
        case .streak3: "Complete a challenge 3 days in a row."
        case .streak7: "Complete a challenge 7 days in a row."
        case .streak30: "Complete a challenge 30 days in a row."
        case .fullMonth: "Fill the Monthly Challenge ring."
        case .reps100: "Log 100 reps in all."
        case .reps1000: "Log 1,000 reps in all."
        }
    }
    var symbol: String {
        switch self {
        case .firstChallenge: "flag.fill"
        case .streak3: "flame"
        case .streak7: "flame.fill"
        case .streak30: "flame.circle.fill"
        case .fullMonth: "circle.circle.fill"
        case .reps100: "100.circle.fill"
        case .reps1000: "star.circle.fill"
        }
    }

    static let storageKey = "earnedBadges"

    /// Badges the challenges earn right now.
    static func earned(by challenges: [Challenge], monthlyGoal: Int) -> Set<Badge> {
        var set: Set<Badge> = []
        if !challenges.isEmpty { set.insert(.firstChallenge) }
        let streak = longestStreak(challenges)
        if streak >= 3 { set.insert(.streak3) }
        if streak >= 7 { set.insert(.streak7) }
        if streak >= 30 { set.insert(.streak30) }
        if let month = Calendar.current.dateInterval(of: .month, for: .now) {
            let goal = monthlyGoal > 0 ? monthlyGoal : MonthlyRing.suggested(challenges)
            if MonthlyRing.daysDone(in: month, challenges) >= goal { set.insert(.fullMonth) }
        }
        let reps = challenges.flatMap(\.allGoals).filter { $0.unit == .reps }.flatMap(\.allEntries).reduce(0) { $0 + $1.count }
        if reps >= 100 { set.insert(.reps100) }
        if reps >= 1000 { set.insert(.reps1000) }
        return set
    }

    /// The most days in a row on which at least one challenge was completed.
    static func longestStreak(_ challenges: [Challenge]) -> Int {
        let cal = Calendar.current
        guard let first = challenges.map(\.startDate).min() else { return 0 }
        var day = cal.startOfDay(for: first), run = 0, best = 0
        let today = cal.startOfDay(for: .now)
        while day <= today {
            // REM: amber 224, his Rep Crew streak rule: a day none of your running challenges is on (My Week) is
            // REM: skipped — it neither counts nor breaks the streak.
            let due = challenges.filter { $0.dayNumber(on: day) != nil && $0.isScheduled(on: day) }
            if due.isEmpty {
                // rest day
            } else if due.contains(where: { $0.isComplete(on: day) }) {
                run += 1; best = max(best, run)
            } else if day < today {
                run = 0
            }
            day = cal.date(byAdding: .day, value: 1, to: day) ?? today.addingTimeInterval(86_400)
        }
        return best
    }

    static func decode(_ stored: String) -> Set<Badge> { Set(stored.split(separator: ",").compactMap { Badge(rawValue: String($0)) }) }
    static func encode(_ set: Set<Badge>) -> String { allCases.filter(set.contains).map(\.rawValue).joined(separator: ",") }
}

/// Watches for newly earned badges and shows the pop-up. Attach to the Challenges screen.
struct BadgeWatcher: ViewModifier {
    let challenges: [Challenge]
    @AppStorage(Badge.storageKey) private var stored = ""
    @AppStorage(MonthlyRing.goalKey) private var monthlyGoal = 0
    @State private var justEarned: Badge?

    func body(content: Content) -> some View {
        content
            .task(id: signature) { check() }
            .alert(justEarned.map { "You earned \($0.title)" } ?? "", isPresented: Binding(get: { justEarned != nil }, set: { if !$0 { justEarned = nil } })) {
                Button("OK") { justEarned = nil }
            } message: {
                Text(justEarned?.how ?? "")
            }
    }

    /// Changes whenever a rep is logged or a challenge is added, so the check runs then.
    private var signature: Int {
        challenges.count * 1_000_003 + challenges.flatMap(\.allGoals).flatMap(\.allEntries).count
    }

    private func check() {
        let had = Badge.decode(stored)
        let now = had.union(Badge.earned(by: challenges, monthlyGoal: monthlyGoal))
        guard now != had else { return }
        stored = Badge.encode(now)
        // One pop-up at a time: the newest badge in list order. Others still light up in the grid.
        justEarned = Badge.allCases.last { now.contains($0) && !had.contains($0) }
    }
}

struct BadgesScreen: View {
    @AppStorage(Badge.storageKey) private var stored = ""

    var body: some View {
        let earned = Badge.decode(stored)
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 16) {
                ForEach(Badge.allCases) { badge in
                    let on = earned.contains(badge)
                    VStack(spacing: 8) {
                        Image(systemName: badge.symbol)
                            .font(.system(size: 56))
                            .foregroundStyle(on ? Color.yellow : Color.secondary.opacity(0.4))
                            .accessibilityHidden(true)
                        Text(badge.title).font(AppFont.bodyBold).multilineTextAlignment(.center)
                        Text(on ? "Earned" : badge.how).font(AppFont.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, minHeight: 200)
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("badge-\(badge.rawValue)")
                }
            }
            .padding()
        }
        .navigationTitle("Badges")
    }
}
