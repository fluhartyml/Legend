//
//  CrewLeaderSection.swift
//  Legend
//
//  Home's Crew Leader section: each running challenge you lead, with who has logged today, and Message Crew.
//
//  REM: amber 288 (checklist #78, Rep Crew 9e42d48, f83e6d2, 98ddd47). Settled 2026-11-08: Rep Crew's features merge
//  REM: into Legend ("legend bbs is the tie breaker"). His Rep Crew word, 2026-10-25: Home "integrated with the user
//  REM: profile", headed by role (Head Coach, Coach, Crew Leader, Crew Member), and 2026-10-26: "crew member should say
//  REM: 'My Memberships' because it is plural you have more than one challenge".
//  REM: What came over: this section, and the My Memberships heading on Home's menu rows (MainMenu.swift). Log Weight
//  REM: was already on Home (amber 174, 241).
//  REM: What stayed Legend's: Rep Crew's Head Coach and Coach sections are quick links to Must-Read, Coaches, Crew Name,
//  REM: Access Levels, New Crew Members, User List and Crew Directory. In Legend every one of those is a Sysop Menu
//  REM: command, and his Legend rule is "map out a bbs structure so commands arnt listed in multiple areas" (TestFlight
//  REM: note 2026-10-30), so they stay in the Sysop Menu and aren't repeated on Home. Archive Challenge stays on the
//  REM: challenge's page (amber 225) for the same reason; the row here opens that page.
//

import SwiftData
import SwiftUI

struct CrewLeaderSection: View {
    /// Your running challenges. The ones you lead are picked out here.
    let challenges: [Challenge]
    @State private var crewKey: String? = UserDefaults.standard.string(forKey: "crewKey")
    /// crewID → (who's done today, how many are on the board).
    @State private var today: [String: (done: [String], total: Int)] = [:]

    private var leading: [Challenge] {
        guard let crewKey else { return [] }
        return challenges.filter { !$0.crewID.isEmpty && $0.leaderID == crewKey && $0.isActive }
    }

    var body: some View {
        Group {
            if !leading.isEmpty {
                Section {
                    ForEach(leading) { challenge in
                        NavigationLink { ChallengeDetail(challenge: challenge) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(challenge.title).font(AppFont.bodyBold)
                                Text(todayText(challenge)).font(AppFont.body).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                        .accessibilityIdentifier("ledChallenge")
                        // Its own row: two buttons in one List row both fire on a tap (Rep Crew PhotoBoard REM).
                        // His Rep Crew word, 2026-10-25: "the message bubble should be apple blue and not android green".
                        if let shared = challenge.sharedListing {
                            NavigationLink { SharedBoardScreen(challenge: shared, showsJoin: false) } label: {
                                Label {
                                    Text("Message Crew").font(AppFont.body)
                                } icon: {
                                    Image(systemName: "bubble.left.fill").foregroundStyle(.blue)
                                }
                            }
                            .accessibilityIdentifier("messageCrew")
                        }
                    }
                } header: {
                    Text("Crew Leader").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                }
            }
        }
        .task(id: challenges.map(\.crewID).joined()) { await load() }
    }

    /// "3 of 7 done today: Ann, Bo, Cy" or "No one has finished today yet · 7 on the board".
    private func todayText(_ challenge: Challenge) -> String {
        guard let found = today[challenge.crewID] else { return "Checking today's board…" }
        if found.done.isEmpty { return "No one has finished today yet · \(found.total) on the board" }
        return "\(found.done.count) of \(found.total) done today: \(found.done.joined(separator: ", "))"
    }

    private func load() async {
        guard let key = await SharedChallenges.crewKey() else { return }
        crewKey = key
        for challenge in leading {
            guard let shared = challenge.sharedListing, let day = shared.dayNumber else { continue }
            let rows = await SharedChallenges.standings(shared, day: day, crewKey: key).filter { !$0.disqualified }
            today[challenge.crewID] = (rows.filter(\.complete).map { $0.name.isEmpty ? "A member" : $0.name }, rows.count)
        }
    }
}
