//
//  LeaderboardTab.swift
//  Legend
//
//  The high-score screen. REM: his direction, 2026-10-30: "the points leaderboard first, with swipeable sheets
//  of each challenge's leaderboard behind it". Details are worked out when we work on the leaderboard (his word).
//  REM: LF-007, his words (Legend 175): "This probably shouldnt be hidden behind a reveal". So High Scores (your league
//  REM: card, This Week, All Time) is the top of this tab itself, not a row to tap; Door Scores and Challenge Boards come
//  REM: right after it, then how points are earned. Pull down to refresh.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

struct LeaderboardTab: View {
    @State private var reload = 0

    var body: some View {
        MenuFrame(page: "Leaderboard") {
            // REM: amber 232: points, awards and weekly leagues (Rewards.swift) — "the points leaderboard first".
            HighScoresSections(reload: reload)
            Section {
                // REM: amber 229: every running challenge's board, swiped through (ChallengeBoards.swift).
                NavigationLink { ChallengeBoards() } label: {
                    MenuRow(title: "Crew Boards", icon: "list.number")
                }
                PlannedRow(title: "Game Scores", icon: "rectangle.stack.fill")
            } header: {
                Text("More Leaderboards").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            }
            HighScoresExplainers()
        }
        #if !os(tvOS)
        .refreshable { reload += 1 }
        #endif
    }
}
