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
                // REM: amber 232: points, awards and weekly leagues (Rewards.swift) — "the points leaderboard first".
                NavigationLink { HighScoresView() } label: {
                    MenuRow(title: "High Scores", icon: "star.circle.fill")
                }
                PlannedRow(title: "Door Scores", icon: "rectangle.stack.fill")
            }
            Section {
                // REM: amber 229: every running challenge's board, swiped through (ChallengeBoards.swift).
                NavigationLink { ChallengeBoards() } label: {
                    MenuRow(title: "Challenge Boards", icon: "list.number")
                }
            }
        }
    }
}
