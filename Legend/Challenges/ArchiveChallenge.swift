//
//  ArchiveChallenge.swift
//  Legend
//
//  Archive a challenge before its last day: "Archive <title>?" → Start Again from it, or Archive for Everyone. It moves to
//  Finished on every phone on it, and everyone on it gets "Leader <handle> archived this challenge."
//
//  REM: amber 225 (checklist #15, Rep Crew 5f90a38 + b409eb8). Settled 2026-11-08: Rep Crew's features merge into Legend.
//  REM: His Rep Crew words 2026-10-24: "i also want to close a challenge … it sould say coach so and so closed this
//  REM: challenge" · "or crew leader"; 10-31: "it can be undone because you just make a new one from the closed one"; his
//  REM: TestFlight note 10-30, "Archive challenge change the wording of this prompt" → Archive …? / Start Again from it /
//  REM: Archive for Everyone.
//  REM: Rep Crew's way, no new iCloud type: a CrewMessage named closed.<crewID> (kind "closed") that counts only when the
//  REM: challenge's leader wrote it (CloudKit's creator), and the leader's own CrewChallenge ends now (endsAt) so it drops
//  REM: off everyone's lists. Rep Crew's iCloud container (his word 2026-11-08 21:1x/21:2x).
//  REM: PARKED part: a coach, or anyone at the leader's level or above, archiving someone else's challenge. That trusts
//  REM: Rep Crew coach IDs and access levels, which Legend's Sysop / Co-Sysops (Legend board keys) can't match; it comes
//  REM: with the move back to Rep Crew (his word 21:3x: container changes wait until then).
//

import CloudKit
import Foundation
import SwiftData

extension Challenge {
    /// Archived before its last day (this device knows: you archived it, or its leader did).
    var isArchived: Bool { !crewID.isEmpty && ArchivedChallenges.ids.contains(crewID) }
}

enum ArchivedChallenges {
    private static let key = "archivedChallenges"
    static var ids: Set<String> { Set((UserDefaults.standard.string(forKey: key) ?? "").split(separator: ",").map(String.init)) }
    static func add(_ crewID: String) {
        guard !crewID.isEmpty else { return }
        UserDefaults.standard.set((ids.union([crewID])).sorted().joined(separator: ","), forKey: key)
    }
}

extension SharedChallenges {
    /// The leader archives their challenge for everyone on it.
    @MainActor static func archive(_ challenge: Challenge, crewKey: String, handle: String) async {
        ArchivedChallenges.add(challenge.crewID)
        guard !challenge.crewID.isEmpty, challenge.leaderID == crewKey else { return }
        let notice = CKRecord(recordType: "CrewMessage", recordID: CKRecord.ID(recordName: "closed.\(challenge.crewID)"))
        notice["crewID"] = challenge.crewID
        notice["text"] = "Leader \(handle.isEmpty ? "" : handle + " ")archived this challenge."
        notice["senderID"] = crewKey
        notice["senderName"] = handle
        notice["kind"] = "closed"
        notice["toID"] = "everyone"
        notice["sentAt"] = Date.now
        notice["title"] = "🔒 \(handle)"
        _ = try? await space.modifyRecords(saving: [notice], deleting: [], savePolicy: .allKeys)
        if let record = try? await space.record(for: CKRecord.ID(recordName: challenge.crewID)) {
            record["endsAt"] = Date.now
            _ = try? await space.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
        }
    }

    /// Challenges you joined whose leader archived them: marked here too.
    @MainActor static func pickUpArchives(_ challenges: [Challenge], crewKey: String) async {
        let joined = challenges.filter { !$0.crewID.isEmpty && $0.leaderID != crewKey && !$0.isArchived && !$0.isFinished }
        guard !joined.isEmpty,
              let found = try? await space.records(for: joined.map { CKRecord.ID(recordName: "closed.\($0.crewID)") }) else { return }
        for challenge in joined {
            if case .success(let record)? = found[CKRecord.ID(recordName: "closed.\(challenge.crewID)")],
               creator(of: record, crewKey: crewKey) == challenge.leaderID {
                ArchivedChallenges.add(challenge.crewID)
            }
        }
    }
}
