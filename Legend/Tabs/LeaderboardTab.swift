//
//  LeaderboardTab.swift
//  Legend
//
//  The high-score screen. REM: his direction, 2026-10-30: "the points leaderboard first, with swipeable sheets
//  of each challenge's leaderboard behind it". Details are worked out when we work on the leaderboard (his word).

import SwiftUI

struct LeaderboardTab: View {
    var body: some View {
        MenuFrame(page: "Leaderboard") {
            Section {
                PlannedRow(title: "High Scores", icon: "star.circle.fill")
                PlannedRow(title: "Door Scores", icon: "rectangle.stack.fill")
            }
        }
    }
}
