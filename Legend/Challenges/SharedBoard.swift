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

/// Everyone else's public challenges, each opening to its board (rows for the Available drop-down, amber 223).
struct EveryonesChallenges: View {
    let listings: [SharedChallenge]

    var body: some View {
        if listings.isEmpty {
            EmptyLine("No one else's public challenges right now.", icon: "person.3")
        }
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
    }
}

/// One shared challenge: what it asks, who leads it, and today's board.
struct SharedBoardScreen: View {
    let challenge: SharedChallenge
    /// False on a challenge that's already one of yours.
    var showsJoin = true
    @State private var rows: [Standing] = []
    @State private var loaded = false
    /// Finished-challenge counts by member, for the seals (amber 231).
    @State private var seals: [String: Int] = [:]
    /// Yours in Rep Crew's container, so the leader's board offers Ban from Challenge (amber 267).
    @State private var myCrewKey: String?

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
            // REM: amber 271: the leader and the crew's members talk here (CrewMessages.swift).
            if let myCrewKey, challenge.leaderID == myCrewKey || rows.contains(where: { $0.id == myCrewKey && !$0.disqualified }) {
                CrewMessagesSection(challenge: challenge, crewKey: myCrewKey)
            }
            if let day = challenge.dayNumber {
                Section {
                    if rows.isEmpty {
                        EmptyLine(loaded ? "No one has logged today yet." : "Loading the board…", icon: "list.number")
                    }
                    ForEach(rows) { row in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.name.isEmpty ? "A member" : row.name).font(AppFont.bodyBold)
                                // REM: amber 228 (Rep Crew df5bcd6), his ask 2026-10-29: "crew leader board that shows
                                // REM: how many reps you have to go".
                                if let toGo = toGo(row) {
                                    Text(toGo).font(AppFont.body).foregroundStyle(.secondary).monospacedDigit()
                                }
                                // REM: amber 238: matched Health minutes and calories, when that member shares them.
                                if row.minutes > 0 || row.calories > 0 {
                                    Text([row.minutes > 0 ? "\(row.minutes) min" : nil, row.calories > 0 ? "\(row.calories) cal" : nil]
                                        .compactMap { $0 }.joined(separator: " · ") + " from Health")
                                        .font(AppFont.body).foregroundStyle(.secondary).monospacedDigit()
                                }
                            }
                            Spacer()
                            // REM: amber 231: one seal and ×count (ChallengeSeal.swift).
                            ChallengeSeal(count: seals[row.id] ?? 0)
                            Text("\(row.reps)\(row.complete ? " ✓" : "")").font(AppFont.body).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                        .modifier(BanFromChallenge(challenge: challenge, row: row, myCrewKey: myCrewKey) {
                            if let index = rows.firstIndex(where: { $0.id == row.id }) {
                                rows[index].name = "Disqualified"
                                rows[index].disqualified = true
                            }
                        })
                    }
                } header: {
                    Text("Day \(day) of \(challenge.days) · \(rows.filter(\.complete).count) of \(rows.count) done")
                        .font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                }
                // Keeps the board current while it's open.
                .task(id: day) {
                    while !Task.isCancelled {
                        if let key = await SharedChallenges.crewKey() {
                            myCrewKey = key
                            rows = await SharedChallenges.standings(challenge, day: day, crewKey: key)
                            #if !os(tvOS)
                            WidgetSync.saveOthers(crewID: challenge.id, day: day, standings: rows)   // A-233: the widget's board
                            #endif
                            for row in rows where seals[row.id] == nil {
                                seals[row.id] = await SharedChallenges.finishedChallenges(row.id, crewKey: key)
                            }
                        }
                        loaded = true
                        try? await Task.sleep(for: .seconds(60))
                    }
                }
            }
        }
        .navigationTitle(challenge.title)
    }

    /// "50 reps to go", or "Goal met". Nil for a challenge whose exercises count in different units.
    /// REM: the board only knows the day's total, so someone who did extra of one exercise but not the other reads
    /// REM: "Not done yet" rather than a number that would be wrong (Rep Crew's rule).
    private func toGo(_ row: Standing) -> String? {
        guard let target = challenge.dailyTotal, target > 0 else { return nil }
        if row.complete { return "Goal met" }
        let left = target - row.reps
        return left > 0 ? "\(challenge.sharedUnit.label(left)) to go" : "Not done yet"
    }
}
