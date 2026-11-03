//
//  Linchpin.swift
//  Legend
//
//  The linchpin: the network every Legend board shares, in its own container, iCloud.com.legend.linchpin.
//  Each board keeps its own content where it is; only what boards need to find and reach each other goes here.
//  REM: his words, 2026-11-01: the shared container "makes it liike the worl wide web ... all the separate bbs instances
//  will be connected to each other eliminating the need for doors that process net mail" · "use my sandbox as a linch pin
//  to connect everyone with" · "we prove it on legend first" · name: "iCloud.com.legend.linchpin" (his "yes") ·
//  "legend is my legacy from the 1990's my first BBS was named LEGEND" · "build the linchpin".
//  REM: keep the hub a mailroom, not a library: small records, no pictures or files (those stay with each board).
//
//  Public database (every Legend board can read):
//    NetworkBoard  record "board-<sysop key>"  one per board on the network: name, tagline, Sysop's handle.
//  The board's id is its Sysop's key in the board's own container, so it's the same for as long as the board exists.
//
//  Piece 1 (build 52): the board directory. Net mail and echo conferences come next, one at a time.

import CloudKit
import Foundation

enum Linchpin {
    static let containerID = "iCloud.com.legend.linchpin"
    private static let container = CKContainer(identifier: containerID)
    private static var hub: CKDatabase { container.publicCloudDatabase }

    /// One board as the network sees it.
    struct NetworkBoard: Identifiable, Equatable {
        let id: String
        let name: String
        let tagline: String
        let sysopHandle: String
        let listed: Date?
        let updated: Date?
    }

    /// A board's id on the network: its Sysop's key.
    static func boardID(sysop: String) -> String { "board-\(sysop)" }

    /// Every board on the network, by name.
    static func boards() async throws -> [NetworkBoard] {
        // REM: "kind" exists only so the directory can be listed; CloudKit can't list a record type without a field to ask on.
        let query = CKQuery(recordType: "NetworkBoard", predicate: NSPredicate(format: "kind == %@", "board"))
        let (results, _) = try await hub.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        return results.compactMap { id, result -> NetworkBoard? in
            guard let record = try? result.get() else { return nil }
            return NetworkBoard(id: id.recordName,
                                name: record["name"] as? String ?? "",
                                tagline: record["tagline"] as? String ?? "",
                                sysopHandle: record["sysopHandle"] as? String ?? "",
                                listed: record.creationDate,
                                updated: record.modificationDate)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// The Sysop puts the board on the network, or brings its entry up to date.
    /// REM: listing is the Sysop's choice (a Claude default, not his ruling yet): a board's name never goes out to every
    /// other board until its Sysop says so.
    /// REM: only the record's maker can change it, so once a Sysop has listed their board nobody else can rewrite it.
    static func list(sysop: String, name: String, tagline: String, sysopHandle: String) async throws {
        let id = CKRecord.ID(recordName: boardID(sysop: sysop))
        let record = (try? await hub.record(for: id)) ?? CKRecord(recordType: "NetworkBoard", recordID: id)
        record["kind"] = "board"
        record["name"] = name
        record["tagline"] = tagline
        record["sysopHandle"] = sysopHandle
        _ = try await hub.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// The Sysop takes the board off the network.
    static func unlist(sysop: String) async throws {
        do {
            _ = try await hub.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: boardID(sysop: sysop))])
        } catch let error as CKError where error.code == .unknownItem {
            return
        }
    }

    // MARK: One-liners (network-wide, shown at logon)
    // REM: his words, 2026-11-02: "the user one liners was usually shown before logoff so it encouraged gracefull log offs
    // instead of dropped carriers. but log in one liners sounds better and probably could be a legend affiliates feature by
    // using the linchpin database". One OneLiner record per line in the hub: text, handle, board name, posted.
    // Small text only (the hub is a mailroom). A line counts only if its writer made it (creator check in the hub).

    struct OneLiner: Identifiable, Equatable {
        let id: String
        let text: String
        let handle: String
        let board: String
        let posted: Date
    }

    /// The newest one-liners from every board, last 7 days, newest first (up to `limit`).
    static func oneLiners(limit: Int = 15) async throws -> [OneLiner] {
        let since = Date().addingTimeInterval(-7 * 86_400)
        let query = CKQuery(recordType: "OneLiner", predicate: NSPredicate(format: "kind == %@ AND posted > %@", "oneliner", since as NSDate))
        let (results, _) = try await hub.records(matching: query, resultsLimit: 100)
        let me = try? await container.userRecordID().recordName
        return results.compactMap { id, result -> OneLiner? in
            guard let record = try? result.get(), let writer = record["writer"] as? String else { return nil }
            let made = record.creatorUserRecordID?.recordName
            guard made == writer || (made == CKCurrentUserDefaultName && writer == me) else { return nil }
            return OneLiner(id: id.recordName, text: record["text"] as? String ?? "", handle: record["handle"] as? String ?? "",
                            board: record["board"] as? String ?? "", posted: record["posted"] as? Date ?? .distantPast)
        }
        .sorted { $0.posted > $1.posted }
        .prefix(limit).map { $0 }
    }

    static func addOneLiner(_ text: String, handle: String, board: String) async throws {
        let writer = try await container.userRecordID().recordName
        let record = CKRecord(recordType: "OneLiner", recordID: CKRecord.ID(recordName: "oneliner-\(UUID().uuidString)"))
        record["kind"] = "oneliner"
        record["writer"] = writer
        record["text"] = String(text.prefix(80))
        record["handle"] = handle
        record["board"] = board
        record["posted"] = Date()
        _ = try await hub.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }
}
