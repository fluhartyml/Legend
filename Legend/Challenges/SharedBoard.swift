//
//  SharedBoard.swift
//  Legend
//
//  Challenges → Everyone's Challenges, and the board of today's reps on each shared challenge.
//
//  REM: amber 214 (Rep Crew 0bf1bc5): "everyone sees every board". Ranked by today's reps, no place labels (his Rep Crew
//  REM: design, 2026-10-22: "i would imply the ranking and not be explicit"). The storage is SharedChallenges.swift.
//

import SwiftUI

/// Everyone else's public challenges, each opening to its board.
struct EveryonesChallenges: View {
    let listings: [SharedChallenge]

    var body: some View {
        if !listings.isEmpty {
            Section {
                ForEach(listings) { listing in
                    NavigationLink { SharedBoardScreen(challenge: listing) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(listing.title).font(AppFont.bodyBold)
                            Text("\(listing.leaderName.isEmpty ? "A member" : listing.leaderName) · \(listing.status)")
                                .font(AppFont.body).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
            } header: {
                Text("Everyone's Challenges").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            }
        }
    }
}

/// One shared challenge: what it asks, who leads it, and today's board.
struct SharedBoardScreen: View {
    let challenge: SharedChallenge
    /// False on a challenge that's already one of yours.
    var showsJoin = true
    @State private var rows: [Standing] = []
    @State private var loaded = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(challenge.status).font(AppFont.title)
                    Text(challenge.goalsText).font(AppFont.body)
                    if !challenge.leaderName.isEmpty {
                        Text("Led by \(challenge.leaderName)").font(AppFont.body).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
                .accessibilityElement(children: .combine)
            }
            // REM: amber 215: Ask to Join, on a challenge that isn't yours.
            if showsJoin { AskToJoinSection(challenge: challenge) }
            if let day = challenge.dayNumber {
                Section {
                    if rows.isEmpty {
                        EmptyLine(loaded ? "No one has logged today yet." : "Loading the board…", icon: "list.number")
                    }
                    ForEach(rows) { row in
                        HStack {
                            Text(row.name.isEmpty ? "A member" : row.name).font(AppFont.bodyBold)
                            Spacer()
                            Text("\(row.reps)\(row.complete ? " ✓" : "")").font(AppFont.body).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text("Day \(day) of \(challenge.days) · \(rows.filter(\.complete).count) of \(rows.count) done")
                        .font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                }
                // Keeps the board current while it's open.
                .task(id: day) {
                    while !Task.isCancelled {
                        if let key = await SharedChallenges.crewKey() {
                            rows = await SharedChallenges.standings(challenge, day: day, crewKey: key)
                        }
                        loaded = true
                        try? await Task.sleep(for: .seconds(60))
                    }
                }
            }
        }
        .navigationTitle(challenge.title)
    }
}
