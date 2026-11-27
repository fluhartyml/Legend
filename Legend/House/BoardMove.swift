//
//  BoardMove.swift
//  Legend
//
//  Merge blueprint 0.4 (G-001, B-001): the head coach brings the board's own setup over from the old test container
//  (iCloud.com.sandbox.playground) into Rep Crew's (Board.containerID).
//  REM: CloudKit never moves a record between containers, and only a record's creator can change it, so "move" means
//  the head coach's own app reads what it made in the old container and saves it again in the new one.
//  REM: What comes over: System (name, head coach name, web address, Welcome message, tagline, logon sequence, menus,
//  groups/conferences, security table), the survey library, every board and group picture, and the head coach's own
//  events. What does NOT: anything keyed to a person. A person's key is their iCloud user record name IN THAT
//  CONTAINER, so old keys mean nothing here. Coaches, group invite lists, per-person access, follows and mail start
//  clean — blueprint Q2, his 11-09: "you and i will be the only ones to use legend app in rep crew configuration".
//  REM: Read-only on the old container. Every type it writes is a board type Rep Crew never reads, so nothing here
//  shows in Smitty's app (his 2026-11-26 7:11 PM: "If it's added it better not be seen by smittrys group").
//

import CloudKit
import Foundation

enum BoardMove {
    static let oldContainerID = "iCloud.com.sandbox.playground"

    enum MoveError: LocalizedError {
        case notHeadCoachHere, nothingThere, notHeadCoachThere
        var errorDescription: String? {
            switch self {
            case .notHeadCoachHere: return "Only the head coach can bring earlier settings over."
            case .nothingThere: return "There are no earlier settings to bring over."
            case .notHeadCoachThere: return "The earlier settings were made by a different account, so they stay where they are."
            }
        }
    }

    private static var old: CKDatabase { CKContainer(identifier: oldContainerID).publicCloudDatabase }
    private static var new: CKDatabase { CKContainer(identifier: Board.containerID).publicCloudDatabase }
    private static let systemID = CKRecord.ID(recordName: "system")
    private static let surveyID = CKRecord.ID(recordName: "survey")

    /// True when this account made the record (CloudKit names your own records' creator "__defaultOwner__").
    private static func made(_ record: CKRecord, by key: String) -> Bool {
        guard let name = record.creatorUserRecordID?.recordName else { return false }
        return name == CKCurrentUserDefaultName || name == key
    }

    private static func fetch(_ id: CKRecord.ID, in db: CKDatabase) async throws -> CKRecord? {
        do { return try await db.record(for: id) } catch let error as CKError where error.code == .unknownItem { return nil }
    }

    /// Brings everything over. Returns one plain line per thing that came across, for the screen to show.
    static func bringOver() async throws -> [String] {
        let newKey = try await Board.myKey()
        guard try await Board.sysopKey(myKey: newKey) == newKey else { throw MoveError.notHeadCoachHere }
        let oldKey = try await CKContainer(identifier: oldContainerID).userRecordID().recordName
        guard let oldSystem = try await fetch(systemID, in: old) else { throw MoveError.nothingThere }
        guard made(oldSystem, by: oldKey) else { throw MoveError.notHeadCoachThere }
        var done: [String] = []

        // System: every board-wide setting, none of the per-person ones (coSysops are old keys).
        let newSystem = try await new.record(for: systemID)
        for field in ["name", "sysopName", "webAddress", "shuttleText", "tagline", "logon", "menus", "accessTable"] {
            if let value = oldSystem[field] { newSystem[field] = value }
        }
        var conferences: [Conference] = []
        if let json = oldSystem["conferences"] as? String,
           let decoded = try? JSONDecoder().decode([Conference].self, from: Data(json.utf8)) {
            // REM: invite lists hold old keys; the group itself (name, rule, look, id) comes over.
            conferences = decoded.map { var c = $0; c.invited = nil; c.invitedOn = nil; return c }
            newSystem["conferences"] = String(decoding: try JSONEncoder().encode(conferences), as: UTF8.self)
        }
        _ = try await new.modifyRecords(saving: [newSystem], deleting: [], savePolicy: .changedKeys)
        done.append("System settings, menus, logon steps and security levels")
        if !conferences.isEmpty { done.append("\(conferences.count) group\(conferences.count == 1 ? "" : "s"), without their invite lists") }

        // Survey library.
        if let survey = try await fetch(surveyID, in: old), made(survey, by: oldKey), let json = survey["json"] as? String {
            let record = try await fetch(surveyID, in: new) ?? CKRecord(recordType: "Survey", recordID: surveyID)
            record["json"] = json
            _ = try await new.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
            done.append("Surveys")
        }

        // Pictures: the board's own slots, then each group's banner and avatar (group ids are kept, so names match).
        let names = BoardImageSlot.allCases.map(\.recordName)
            + conferences.flatMap { ["conf-banner-\($0.id.uuidString)", "conf-avatar-\($0.id.uuidString)"] }
        var pictures = 0
        for name in names {
            let id = CKRecord.ID(recordName: name)
            guard let picture = try await fetch(id, in: old), made(picture, by: oldKey),
                  let url = (picture["image"] as? CKAsset)?.fileURL else { continue }
            // REM: the fetched asset file is temporary; copy it before saving it again.
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("move-\(UUID().uuidString)")
            try FileManager.default.copyItem(at: url, to: file)
            defer { try? FileManager.default.removeItem(at: file) }
            let record = try await fetch(id, in: new) ?? CKRecord(recordType: "BoardImage", recordID: id)
            record["image"] = CKAsset(fileURL: file)
            _ = try await new.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
            pictures += 1
        }
        if pictures > 0 { done.append("\(pictures) picture\(pictures == 1 ? "" : "s")") }

        // The head coach's own events, under the new key. RSVPs are other people's records and stay behind.
        let query = CKQuery(recordType: "Event", predicate: NSPredicate(format: "kind == %@", "event"))
        let (results, _) = try await old.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        var events = 0
        for (id, result) in results {
            guard let event = try? result.get(), made(event, by: oldKey), event["author"] as? String == oldKey else { continue }
            let record = try await fetch(id, in: new) ?? CKRecord(recordType: "Event", recordID: id)
            record["kind"] = "event"
            record["author"] = newKey
            record["handle"] = event["handle"]
            record["details"] = event["details"]
            record["posted"] = event["posted"]
            _ = try await new.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
            events += 1
        }
        if events > 0 { done.append("\(events) event\(events == 1 ? "" : "s")") }
        return done
    }
}
