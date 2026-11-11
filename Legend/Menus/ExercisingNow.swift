//
//  ExercisingNow.swift
//  Legend
//
//  Crew Members → who's exercising now, one live row per person, not behind a reveal; tap one to see their page with
//  the challenges they're on right now.
//
//  REM: GV-113, his words (Legend 177 TestFlight, 17:5x): "the "online now" should be dynamic and sgow the name of the
//  REM: person on. and then is it possible to click the exercizer? Smitty Exercizing now> ?" · GV-113.2: tap the
//  REM: exerciser and see their current session — "what you suggested was creeping into my thoughts, you just
//  REM: articulated it". Claude's note on the sheet, kept: only what they already share with the crew; private stats stay
//  REM: private. Their routine lives in their own iCloud (private), so it isn't shown; their public challenges are.

import CloudKit
import SwiftUI

/// The link from a Legend user key to the same person's ID in Rep Crew's container, so their public challenges can be
/// found from their page. It rides on the LegendProfile record (A-251, `legendprofile.<Legend key>`, owner = Rep Crew
/// ID): no new record type or field. CloudKit says who wrote the record, so a link someone else wrote is ignored.
enum CrewLink {
    private static var database: CKDatabase { SharedChallenges.space }
    private static func recordID(_ boardKey: String) -> CKRecord.ID { CKRecord.ID(recordName: "legendprofile.\(boardKey)") }

    /// Writes your own link once (and again if it ever points somewhere else). Phone fields on the record are left alone.
    static func publishMine(boardKey: String) async {
        guard let crewID = await SharedChallenges.crewKey() else { return }
        let id = recordID(boardKey)
        let existing = try? await database.record(for: id)
        if let existing, existing["owner"] as? String == crewID { return }
        let record = existing ?? CKRecord(recordType: "LegendProfile", recordID: id)
        record["owner"] = crewID
        record["updatedAt"] = Date.now
        _ = try? await database.save(record)
    }

    /// Their Rep Crew ID, when they wrote the link themselves; nil otherwise.
    static func crewID(of boardKey: String) async -> String? {
        guard let record = try? await database.record(for: recordID(boardKey)),
              let owner = record["owner"] as? String else { return nil }
        let creator = record.creatorUserRecordID?.recordName
        if creator == owner { return owner }
        if creator == CKCurrentUserDefaultName, await SharedChallenges.crewKey() == owner { return owner }
        return nil
    }
}

/// The top of Crew Members: everyone on now, by name, each a tap to their page. Refreshes every 30 seconds while shown.
struct ExercisingNowRows: View {
    @EnvironmentObject private var session: Session
    @State private var on: [Caller]?

    var body: some View {
        Section {
            if let on {
                if on.isEmpty { EmptyLine("Nobody else is exercising right now.", icon: "figure.run") }
                ForEach(on) { caller in
                    NavigationLink { UserCard(caller: caller) } label: {
                        HStack(spacing: 12) {
                            CallerAvatar(key: caller.id)
                            Text(caller.handle).font(AppFont.bodyBold).lineLimit(1)
                            Text("· Exercising now").font(AppFont.body).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .accessibilityLabel("\(caller.handle), exercising now")
                }
            } else {
                ProgressView()
            }
        } header: {
            Text("Exercising Now").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
        .task {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    private func load() async {
        guard let callers = try? await Board.allCallers().filter({ $0.id != session.myKey && session.showsOnline($0) }),
              let presence = try? await Board.presences(callers.map(\.id)) else { if on == nil { on = [] }; return }
        on = callers.filter { presence[$0.id]?.isOnline == true }
            .sorted { $0.handle.localizedCompare($1.handle) == .orderedAscending }
    }
}

/// On a crew member's page: the public challenges they're on today, each a tap to its board.
struct CurrentSession: View {
    let caller: Caller
    @State private var running: [SharedChallenge] = []

    var body: some View {
        Group {
            if !running.isEmpty {
                Section {
                    ForEach(running) { challenge in
                        NavigationLink { SharedBoardScreen(challenge: challenge) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(challenge.title).font(AppFont.bodyBold)
                                Text("\(challenge.status) · \(challenge.goalsText)").font(AppFont.body).foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Their challenges now").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard let crewID = await CrewLink.crewID(of: caller.id) else { return }
        let mine = await SharedChallenges.crewKey() ?? ""
        running = await SharedChallenges.publicChallenges(crewKey: mine)
            .filter { $0.leaderID == crewID && $0.dayNumber != nil }
    }
}
