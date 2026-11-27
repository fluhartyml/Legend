//
//  ChallengeBans.swift
//  Legend
//
//  A challenge's leader removes someone for good: their name shows as Disqualified on the board, and they can't rejoin.
//
//  REM: amber 267 (checklist #57, Rep Crew 61b8870, 4aee9ff). Settled 2026-11-08: Rep Crew's features merge into Legend.
//  REM: His Rep Crew words, 2026-10-22: "the leader can kick ban anyone that posts pervy pictures" · "if a crew member is
//  REM: banned their name is replaced on leaderboards as 'Disqualified'".
//  REM: Rep Crew's own record type, already in Production in its container, so no iCloud schema change (his 21:3x):
//    CrewBan  name = ban.<crewID>.<memberID>   crewID, memberID, memberName, bannedBy
//  REM: A ban counts only when CloudKit says the challenge's leader made it. A ban made in Rep Crew holds in Legend, and
//  REM: the other way round. (Rep Crew also honors its coaches' bans; Legend can't tell who those are across containers.)
//  REM: Legend's shared challenges carry no photos or messages yet, so the board row is what changes.

import CloudKit
import SwiftUI

extension SharedChallenges {
    /// Who the leader removed from this challenge.
    static func banned(crewID: String, leaderID: String, crewKey: String) async -> Set<String> {
        guard !leaderID.isEmpty else { return [] }
        let query = CKQuery(recordType: LegendTypes.crewBan, predicate: NSPredicate(format: "crewID == %@", crewID))
        guard let (results, _) = try? await space.records(matching: query) else { return [] }
        return Set(results.compactMap { try? $0.1.get() }
            .filter { creator(of: $0, crewKey: crewKey) == leaderID }
            .compactMap { $0["memberID"] as? String })
    }

    /// Leader only: removes someone from the challenge for good, and takes them off its approved list.
    static func ban(_ challenge: SharedChallenge, memberID: String, name: String, crewKey: String) async -> Bool {
        guard challenge.leaderID == crewKey, memberID != crewKey else { return false }
        let record = CKRecord(recordType: LegendTypes.crewBan, recordID: CKRecord.ID(recordName: "ban.\(challenge.id).\(memberID)"))
        record["crewID"] = challenge.id
        record["memberID"] = memberID
        record["memberName"] = name
        record["bannedBy"] = crewKey
        do {
            _ = try await space.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        } catch {
            return false
        }
        if let crew = try? await space.record(for: CKRecord.ID(recordName: challenge.id)),
           var members = crew["memberIDs"] as? [String], members.contains(memberID) {
            members.removeAll { $0 == memberID }
            crew["memberIDs"] = members
            _ = try? await space.modifyRecords(saving: [crew], deleting: [], savePolicy: .changedKeys)
        }
        return true
    }
}

/// Long-press (right-click on a Mac) a row on your own challenge's board → Ban from Challenge, with a confirmation.
struct BanFromChallenge: ViewModifier {
    let challenge: SharedChallenge
    let row: Standing
    let myCrewKey: String?
    var banned: () -> Void
    @State private var confirming = false

    private var canBan: Bool {
        guard let myCrewKey else { return false }
        return challenge.leaderID == myCrewKey && row.id != myCrewKey && !row.disqualified
    }

    func body(content: Content) -> some View {
        if canBan, let myCrewKey {
            content
                .contextMenu {
                    Button(role: .destructive) { confirming = true } label: {
                        Label("Ban from Challenge", systemImage: "nosign")
                    }
                }
                .confirmationDialog("Ban \(row.name.isEmpty ? "them" : row.name)?", isPresented: $confirming, titleVisibility: .visible) {
                    Button("Ban from Challenge", role: .destructive) {
                        Task {
                            if await SharedChallenges.ban(challenge, memberID: row.id, name: row.name, crewKey: myCrewKey) { banned() }
                        }
                    }
                } message: {
                    Text("Their name shows as Disqualified on the board, and they can't rejoin.")
                }
        } else {
            content
        }
    }
}
