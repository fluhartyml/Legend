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
import SwiftUI

extension Challenge {
    /// Archived before its last day (this device knows: you archived it, or its leader did).
    var isArchived: Bool { !crewID.isEmpty && ArchivedChallenges.ids.contains(crewID) }
}

enum ArchivedChallenges {
    private static let key = "archivedChallenges"
    static var ids: Set<String> { Set((UserDefaults.standard.string(forKey: key) ?? "").split(separator: ",").map(String.init)) }
    static func add(_ crewID: String, at date: Date = .now) {
        guard !crewID.isEmpty else { return }
        UserDefaults.standard.set((ids.union([crewID])).sorted().joined(separator: ","), forKey: key)
        if closedAt(crewID) == nil { setClosedAt(date, for: crewID) }
    }

    // REM: amber 230 (Rep Crew 83a1c22): when it was closed, for "Closed Nov 8" on the challenge. "crewID\tseconds" lines,
    // REM: this device only (Rep Crew's way, closedChallengeDates); a joined challenge takes the date of the leader's notice.
    private static let datesKey = "closedChallengeDates"

    static func closedAt(_ crewID: String) -> Date? {
        for line in (UserDefaults.standard.string(forKey: datesKey) ?? "").split(separator: "\n") {
            let parts = line.split(separator: "\t").map(String.init)
            if parts.count == 2, parts[0] == crewID, let seconds = Double(parts[1]) { return Date(timeIntervalSince1970: seconds) }
        }
        return nil
    }

    static func setClosedAt(_ date: Date, for crewID: String) {
        var lines = (UserDefaults.standard.string(forKey: datesKey) ?? "").split(separator: "\n").map(String.init)
            .filter { !$0.hasPrefix(crewID + "\t") }
        lines.append("\(crewID)\t\(date.timeIntervalSince1970)")
        UserDefaults.standard.set(lines.joined(separator: "\n"), forKey: datesKey)
    }
}

extension SharedChallenges {
    /// The leader archives their challenge for everyone on it.
    @MainActor static func archive(_ challenge: Challenge, crewKey: String, handle: String) async {
        ArchivedChallenges.add(challenge.crewID)
        guard !challenge.crewID.isEmpty, challenge.leaderID == crewKey else { return }
        let notice = CKRecord(recordType: LegendTypes.crewMessage, recordID: CKRecord.ID(recordName: "closed.\(challenge.crewID)"))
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
                ArchivedChallenges.add(challenge.crewID, at: record.creationDate ?? .now)
            }
        }
    }
}

/// Who started a challenge and when, and when it closed.
/// REM: amber 230 (checklist #20, Rep Crew 83a1c22). His word 2026-10-25: "it should [show] who is sponsoring or created the
/// REM: challenge and the date started and date closed if closed". Rep Crew showed it on its Crew Boards; Legend has no
/// REM: per-challenge board page, so it sits under the challenge's status. The leader's handle comes from the challenge's
/// REM: shared record (leaderName) in Rep Crew's container; nothing new is stored there.
struct ChallengeByline: View {
    let challenge: Challenge
    @AppStorage("crewKey") private var crewKey = ""
    @State private var leaderName = ""

    private var mine: Bool { challenge.leaderID.isEmpty || challenge.leaderID == crewKey }

    private var leader: String {
        if mine { return "you" }
        return leaderName.isEmpty ? "a leader" : leaderName
    }

    private var closed: Date? {
        if challenge.isArchived { return ArchivedChallenges.closedAt(challenge.crewID) }
        return challenge.isFinished ? challenge.lastDay : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Started by \(leader) · \(challenge.startDate.formatted(.dateTime.month(.abbreviated).day()))")
            if challenge.isFinished {
                Text("Closed" + (closed.map { " " + $0.formatted(.dateTime.month(.abbreviated).day()) } ?? ""))
            }
        }
        .font(AppFont.body).foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
        .task(id: challenge.crewID) {
            guard !mine, !challenge.crewID.isEmpty,
                  let record = try? await SharedChallenges.space.record(for: CKRecord.ID(recordName: challenge.crewID)) else { return }
            leaderName = record["leaderName"] as? String ?? ""
        }
    }
}
