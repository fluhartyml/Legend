//
//  StartOver.swift
//  Legend
//
//  The Sysop's "Start Over at Next Launch": that caller's next launch acts like their first login — the User Agreement,
//  then the new user application and survey — without deleting the account.
//
//  REM: amber 249 (checklist #39, Rep Crew StartOver.swift 97a8ad6). His words for Rep Crew, 2026-10-25: "is there a long
//  REM: press option for me to 'factory reset' or make a users next log in act like their first login without deleting
//  REM: their user account? on the bbs we reset their account by deleting their user account, then they lost their user
//  REM: number" · "yes build it". Built in Legend 2026-11-09 at his word ("yes do the icloud lines first").
//  REM: NOTHING TO DEPLOY: StartOver and StartOverDone are already in the board container's Production schema
//  REM: (CloudKit-Schema.ckdb, imported and deployed by him 2026-10-30). Last night's note said a new type was needed —
//  REM: it was wrong; checked 2026-11-09 against the schema file.
//  REM: Legend's board, Legend's keys: the Sysop (Legend's rule beats Rep Crew's head coach) writes StartOver
//  REM: "startover.<caller key>"; it counts only when the Sysop wrote it. The caller's own device writes StartOverDone
//  REM: "startover.done.<caller key>" (requestedAt copied) the moment it starts over, so the same request never fires twice
//  REM: and a new phone or a reinstall doesn't start over again for an old request.
//  REM: Kept: the account, user number, level, flags the Sysop set, validation, posts and challenges. Asked again: the
//  REM: User Agreement, then handle, real name and the new user survey (the application rewrites the Caller record).
//

import CloudKit
import SwiftUI

enum StartOverKeys {
    /// Set while this caller is starting over, until the application is sent.
    static let startingOver = "legendStartingOver"
}

extension Board {
    /// The board's public database (Board keeps its own handle private).
    private static var startOverSpace: CKDatabase { CKContainer(identifier: containerID).publicCloudDatabase }

    private static func startOverID(_ key: String) -> CKRecord.ID { CKRecord.ID(recordName: "startover.\(key)") }
    private static func startOverDoneID(_ key: String) -> CKRecord.ID { CKRecord.ID(recordName: "startover.done.\(key)") }

    private static func writer(of record: CKRecord, myKey: String) -> String? {
        guard let name = record.creatorUserRecordID?.recordName else { return nil }
        return name == CKCurrentUserDefaultName ? myKey : name
    }

    /// The Sysop: this caller's next launch acts like their first login.
    static func requestStartOver(for key: String) async throws {
        let record = (try? await startOverSpace.record(for: startOverID(key))) ?? CKRecord(recordType: LegendTypes.startOver, recordID: startOverID(key))
        record["memberID"] = key
        record["requestedAt"] = Date.now
        _ = try await startOverSpace.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// This device: true (and marked done) if the Sysop asked this caller to start over since the last time.
    static func takeStartOver(myKey: String, sysop: String) async -> Bool {
        guard myKey != sysop,
              let request = try? await startOverSpace.record(for: startOverID(myKey)),
              writer(of: request, myKey: myKey) == sysop,
              let requestedAt = request["requestedAt"] as? Date else { return false }
        if let done = try? await startOverSpace.record(for: startOverDoneID(myKey)), writer(of: done, myKey: myKey) == myKey,
           let handled = done["requestedAt"] as? Date, handled >= requestedAt { return false }
        let done = (try? await startOverSpace.record(for: startOverDoneID(myKey))) ?? CKRecord(recordType: LegendTypes.startOverDone, recordID: startOverDoneID(myKey))
        done["memberID"] = myKey
        done["requestedAt"] = requestedAt
        _ = try? await startOverSpace.modifyRecords(saving: [done], deleting: [], savePolicy: .changedKeys)
        return true
    }
}

/// "Start Over at Next Launch" — in the Sysop's long-press menu, beside Set Access Level (SetAccessLevel.swift).
struct StartOverButton: View {
    @EnvironmentObject private var session: Session
    let key: String
    let handle: String

    var body: some View {
        Button(role: .destructive) {
            Task {
                do {
                    try await Board.requestStartOver(for: key)
                    session.log("%UN asked \(handle) to start over at next launch")
                } catch {
                    session.log("%UN couldn't ask \(handle) to start over: \(Board.explain(error))")
                }
            }
        } label: {
            Label("Start Over at Next Launch", systemImage: "arrow.counterclockwise.circle")
        }
        .accessibilityIdentifier("startOver")
    }
}
