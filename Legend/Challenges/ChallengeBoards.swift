//
//  ChallengeBoards.swift
//  Legend
//
//  Leaderboard → Challenge Boards: each of your running challenges' boards, one sheet per challenge, swiped through.
//
//  REM: amber 229 (checklist #19, Rep Crew ece4d69 + 8ecf12f): the leaderboard sorted by today's reps, no place labels,
//  REM: and a Leaderboards screen with every board. His Legend direction, 2026-10-30: "the points leaderboard first, with
//  REM: swipeable sheets of each challenge's leaderboard behind it". The points leaderboard is High Scores (amber 232,
//  REM: Rewards.swift). Each sheet is the same board as a challenge's Today's Board
//  REM: (SharedBoard.swift), from Rep Crew's iCloud container: no new data.
//
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI
import SwiftData

struct ChallengeBoards: View {
    @Query(sort: \Challenge.startDate, order: .reverse) private var challenges: [Challenge]
    @AppStorage("archivedChallenges") private var archived = ""   // redraws when one is archived (amber 225)

    /// Running challenges that have a board: ones you made public or joined.
    private var boards: [SharedChallenge] {
        challenges.filter { $0.isActive && !$0.crewID.isEmpty }.compactMap(\.sharedListing)
    }

    var body: some View {
        Group {
            if boards.isEmpty {
                List {
                    EmptyLine("No boards yet. A public challenge you made or joined has one.", icon: "list.number")
                }
            } else {
                #if os(macOS)
                TabView {
                    ForEach(boards) { board in
                        SharedBoardScreen(challenge: board, showsJoin: false).tabItem { Text(board.title) }
                    }
                }
                #else
                TabView {
                    ForEach(boards) { board in SharedBoardScreen(challenge: board, showsJoin: false) }
                }
                .tabViewStyle(.page)
                #endif
            }
        }
        .navigationTitle("Crew Boards")
    }
}

extension Challenge {
    /// This challenge as everyone sees it, for its board. Nil when it has no board.
    var sharedListing: SharedChallenge? {
        guard !crewID.isEmpty else { return nil }
        return SharedChallenge(id: crewID, title: title, startDate: startDate, days: days,
                               goals: sortedGoals.map { .init(name: $0.name, target: $0.dailyTarget, unit: $0.unit.rawValue) },
                               leaderID: leaderID, leaderName: "", isPublic: isPublic)
    }
}
