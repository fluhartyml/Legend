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

import SwiftData
import SwiftUI

// REM: Amber 03.014 (LOCKED), Michael Dec 13: "leaderboard should probably comply with smittys needs and wants… do you think a
// REM: personal statistics page "Statistics" instead of "leaderboard" so you compete against yourself". Smitty: "not really like
// REM: a leaderboard". E-002: everyone is measured against their own goal. So the tab is Statistics (a chart icon): your own
// REM: progress against your own goals (the Swift Charts cards), then Your Stats, moved here from Profile so each thing lives in
// REM: one place. A group's board shows here only when that group's leader turned it on. 03.015 restored the leagues and awards (Michael: "Baseball leags are still exercising.").
struct LeaderboardTab: View {
    @State private var reload = 0
    @Query(sort: \Challenge.startDate, order: .reverse) private var challenges: [Challenge]
    @ObservedObject private var groups = RepCrewGroups.shared

    /// Groups I'm in whose leader switched the board on (off by default).
    private var boardGroups: [Conference] {
        groups.conferences.filter { conference in
            guard let id = conference.repCrewGroupID else { return false }
            return groups.mine.contains(id) && groups.leaderboards.contains(id)
        }
    }

    var body: some View {
        MenuFrame(page: "Statistics") {
            Section {
                NavigationLink { YourStats() } label: {
                    MenuRow(title: "Your Stats", icon: "person.crop.circle.fill")
                }
            }
            if !challenges.isEmpty {
                Section {
                    TrendCards(challenges: challenges)
                } header: {
                    Text("Your Progress").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                } footer: {
                    Text("The last seven days of what you count, against your own goals.").font(AppFont.body)
                }
            }
            if !boardGroups.isEmpty {
                Section {
                    ForEach(boardGroups) { conference in
                        if let id = conference.repCrewGroupID {
                            NavigationLink {
                                List { GroupLeaderboardSection(conference: conference, groupID: id) }
                                    .navigationTitle(conference.name)
                            } label: {
                                MenuRow(title: conference.name, icon: conference.icon)
                            }
                        }
                    }
                } header: {
                    Text("Group Boards").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                } footer: {
                    Text("Shown only for groups whose leader turned the board on.").font(AppFont.body)
                }
            }
            // REM: amber 232: points, awards and weekly leagues (Rewards.swift) — "the points leaderboard first".
            HighScoresSections(reload: reload)
            // REM: Amber 03.015 (LOCKED): Crew Boards shows only when a group leader turned the board on; the dead Game Scores row
            // REM: is gone (Apple's guidance: leave out what doesn't work yet).
            if !boardGroups.isEmpty {
                Section {
                    // REM: amber 229: every running challenge's board, swiped through (ChallengeBoards.swift).
                    NavigationLink { ChallengeBoards() } label: {
                        MenuRow(title: "Crew Boards", icon: "list.number")
                    }
                } header: {
                    Text("Boards").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                }
            }
            HighScoresExplainers()
        }
        #if !os(tvOS)
        .refreshable { reload += 1 }
        #endif
    }
}
