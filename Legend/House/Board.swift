//
//  Board.swift
//  Legend
//
//  The board's storage: CloudKit, container iCloud.com.sandbox.playground. Written fresh, nothing from Rep Crew.
//  REM: his word, 2026-10-30: "no from scratch first bring over only as the element comes up with explicit concent".
//
//  Public database (every caller can read):
//    System      record "system"            the board itself. Whoever creates it is the Sysop (caller #1, the BBS way).
//    Caller      record "caller-<key>"      one per caller: handle, real name. Only its owner can change it.
//    Validation  record "validation-<key>"  made by the Sysop; it counts only when the Sysop created it.
//  Private database (only you):
//    Account     record "account"           your Sign in with Apple ID and email.
//  <key> is the caller's iCloud user record name, so a caller's own records are fetched by name, never searched.
//
//  REM: CloudKit lets only a record's creator change it, so the Sysop can't flip a flag on someone else's Caller.
//  Validation is the Sysop's own record instead, and "who made it" is the proof.

import CloudKit
import Foundation

/// One caller, as everyone on the board sees them.
struct Caller: Identifiable, Hashable {
    let id: String
    var handle: String
    var realName: String
    var applied: Date?
    /// Renegade's AR flags: A–Z now, AA… later. Set by the new user survey.
    var flags: [String] = []
    /// The new user survey, as answered, for the Sysop to read.
    var answers: [SurveyAnswer] = []
    /// The survey question they stopped at with End / Come back later; nil once it's finished (or never started).
    var surveyLeftAt: UUID?
    /// Surveys finished, by id, so an All users survey isn't given twice.
    var surveysTaken: [String] = []
    /// Their ZIP code, 5 digits with an optional -4. Never coordinates.
    /// REM: his words, 2026-11-01: "i dont want to 'follow' them or have location activitys" · "the plus 4 is too precise".
    var zip: String? = nil
    /// Their feed: public (anyone on the system) or private (friends only).
    /// REM: his words, 2026-11-02: "your feed is public or private public to anyone with the app private to only your
    /// friends" · "private means friends only because private my eyes only you might as well not have a feed".
    var feedPrivate = false
}

enum Board {
    static let containerID = "iCloud.com.sandbox.playground"
    private static let container = CKContainer(identifier: containerID)
    private static var board: CKDatabase { container.publicCloudDatabase }
    private static var mine: CKDatabase { container.privateCloudDatabase }

    private static let systemID = CKRecord.ID(recordName: "system")
    private static func callerID(_ key: String) -> CKRecord.ID { CKRecord.ID(recordName: "caller-\(key)") }
    private static func validationID(_ key: String) -> CKRecord.ID { CKRecord.ID(recordName: "validation-\(key)") }

    /// Your key on the board: your iCloud user record name in this container.
    static func myKey() async throws -> String {
        try await container.userRecordID().recordName
    }

    // MARK: Account (private)

    /// Saves your Sign in with Apple ID and email. Apple sends the email only on the very first sign-in,
    /// so a later sign-in (email nil) keeps the one already saved.
    /// REM: his word, 2026-10-30: "i want it to ask log in with apple for an email address either share my or hide my
    /// but an email address".
    static func saveAccount(appleUserID: String, email: String?) async throws {
        let id = CKRecord.ID(recordName: "account")
        let record = (try? await mine.record(for: id)) ?? CKRecord(recordType: "Account", recordID: id)
        record["appleUserID"] = appleUserID
        if let email, !email.isEmpty { record["email"] = email }
        _ = try await mine.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// Your saved email, if Apple ever sent one.
    static func myEmail() async -> String? {
        let record = try? await mine.record(for: CKRecord.ID(recordName: "account"))
        return record?["email"] as? String
    }

    // MARK: Callers (public)

    static func caller(_ key: String) async throws -> Caller? {
        do {
            return caller(from: try await board.record(for: callerID(key)), key: key)
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    static func saveCaller(_ caller: Caller, clearingSurveyPlace: Bool = false, clearingZip: Bool = false) async throws {
        let record = CKRecord(recordType: "Caller", recordID: callerID(caller.id))
        record["handle"] = caller.handle
        record["realName"] = caller.realName
        // REM: "kind" exists only so the Sysop can search for callers; CloudKit can't list a record type without a field to ask on.
        record["kind"] = "caller"
        if !caller.flags.isEmpty { record["flags"] = caller.flags }
        if !caller.answers.isEmpty, let json = try? JSONEncoder().encode(caller.answers) {
            record["answers"] = String(decoding: json, as: UTF8.self)
        }
        // REM: written only when there's a place to keep, or one to clear (a key left unset keeps its old value).
        // Never on a plain application, so applying works even before the field is deployed to production.
        if caller.surveyLeftAt != nil || clearingSurveyPlace { record["surveyLeftAt"] = caller.surveyLeftAt?.uuidString }
        // REM: same reason: written only once there's something in it.
        if !caller.surveysTaken.isEmpty { record["surveysTaken"] = caller.surveysTaken }
        if caller.zip != nil || clearingZip { record["zip"] = caller.zip }
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    /// Every caller on the board, oldest application first.
    static func allCallers() async throws -> [Caller] {
        let query = CKQuery(recordType: "Caller", predicate: NSPredicate(format: "kind == %@", "caller"))
        let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        return results.compactMap { id, result in
            guard let record = try? result.get() else { return nil }
            return caller(from: record, key: String(id.recordName.dropFirst("caller-".count)))
        }
        .sorted { ($0.applied ?? .distantPast) < ($1.applied ?? .distantPast) }
    }

    private static func caller(from record: CKRecord, key: String) -> Caller {
        let answers = (record["answers"] as? String)
            .flatMap { try? JSONDecoder().decode([SurveyAnswer].self, from: Data($0.utf8)) } ?? []
        return Caller(id: key,
                      handle: record["handle"] as? String ?? "",
                      realName: record["realName"] as? String ?? "",
                      applied: record.creationDate,
                      flags: record["flags"] as? [String] ?? [],
                      answers: answers,
                      surveyLeftAt: (record["surveyLeftAt"] as? String).flatMap(UUID.init(uuidString:)),
                      surveysTaken: record["surveysTaken"] as? [String] ?? [],
                      zip: record["zip"] as? String,
                      feedPrivate: (record["feedPrivate"] as? Int ?? 0) == 1)
    }

    /// I make my feed public or private. Its own save, so other saves work before this field is deployed.
    static func saveFeedPrivate(_ on: Bool, myKey: String) async throws {
        let record = try await board.record(for: callerID(myKey))
        record["feedPrivate"] = on ? 1 : 0
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// I change my handle and real name (edit in place on my own profile).
    static func saveName(handle: String, realName: String, myKey: String) async throws {
        let record = try await board.record(for: callerID(myKey))
        record["handle"] = handle
        record["realName"] = realName
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    // MARK: New user survey (public, written by the Sysop)

    private static let surveyID = CKRecord.ID(recordName: "survey")

    /// What Legend puts surveys to. The module stores the keys; Legend names them.
    static let newUserUse = SurveyUse(key: "newUser", label: "New users")
    /// REM: his build 18 note, refined 2026-11-01: "If new user survey, or any survey, is set \"all users\" new and old
    /// that havnt taken it get it in their next login routine".
    static let allUsersUse = SurveyUse(key: "allUsers", label: "All users")

    /// Every survey the Sysop has written; empty when there are none.
    /// REM: anyone could create a record named "survey", so it counts only when the Sysop made it.
    /// REM: build 13 stored one survey here; it opens as the first survey in the library, still in use for new callers.
    static func surveyLibrary(sysop: String, myKey: String) async throws -> SurveyLibrary {
        do {
            let record = try await board.record(for: surveyID)
            guard creator(of: record, myKey: myKey) == sysop, let json = record["json"] as? String else { return SurveyLibrary() }
            let data = Data(json.utf8)
            if let library = try? JSONDecoder().decode(SurveyLibrary.self, from: data) { return library }
            if let single = try? JSONDecoder().decode(Survey.self, from: data), !single.isEmpty {
                let saved = SavedSurvey(title: "New User Survey", saved: record.modificationDate ?? Date(), survey: single)
                return SurveyLibrary(surveys: [saved], assignments: [newUserUse.key: saved.id])
            }
            return SurveyLibrary()
        } catch let error as CKError where error.code == .unknownItem {
            return SurveyLibrary()
        }
    }

    static func saveSurveyLibrary(_ library: SurveyLibrary) async throws {
        let record = CKRecord(recordType: "Survey", recordID: surveyID)
        record["json"] = String(decoding: try JSONEncoder().encode(library), as: UTF8.self)
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    // MARK: Sysop and validation

    /// Tries to create the board. The first caller to apply gets it and is the Sysop; everyone after finds it taken.
    static func claimSysop() async throws -> Bool {
        let record = CKRecord(recordType: "System", recordID: systemID)
        record["name"] = System.starterName
        let (saved, _) = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged)
        switch saved[systemID] {
        case .success: return true
        case .failure(let error as CKError) where error.code == .serverRecordChanged: return false
        case .failure(let error): throw error
        case nil: return false
        }
    }

    /// The Sysop's key, or nil while the board has no Sysop yet.
    static func sysopKey(myKey: String) async throws -> String? {
        do {
            let record = try await board.record(for: systemID)
            return creator(of: record, myKey: myKey)
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    /// The Sysop validates a caller.
    static func validate(_ key: String) async throws {
        let record = CKRecord(recordType: "Validation", recordID: validationID(key))
        record["caller"] = key
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    /// Which of these callers the Sysop has validated.
    static func validated(_ keys: [String], sysop: String, myKey: String) async throws -> Set<String> {
        guard !keys.isEmpty else { return [] }
        let found = try await board.records(for: keys.map(validationID))
        var result = Set<String>()
        for key in keys {
            if case .success(let record)? = found[validationID(key)], creator(of: record, myKey: myKey) == sysop {
                result.insert(key)
            }
        }
        return result
    }

    /// CloudKit names your own records' creator "__defaultOwner__" instead of your key.
    private static func creator(of record: CKRecord, myKey: String) -> String? {
        guard let name = record.creatorUserRecordID?.recordName else { return nil }
        return name == CKCurrentUserDefaultName ? myKey : name
    }

    // MARK: Officers and security levels (on the System record, Sysop only)

    /// The Sysop, the Co-Sysops and the security level table; nil while the board has no Sysop.
    static func systemInfo(myKey: String) async throws -> SystemInfo? {
        do {
            let record = try await board.record(for: systemID)
            guard let sysop = creator(of: record, myKey: myKey) else { return nil }
            var info = SystemInfo(sysop: sysop)
            info.coSysops = record["coSysops"] as? [String] ?? []
            if let name = record["name"] as? String, !name.isEmpty { info.name = name }
            info.sysopName = record["sysopName"] as? String ?? ""
            info.webAddress = record["webAddress"] as? String ?? ""
            info.shuttleText = record["shuttleText"] as? String ?? ""
            info.tagline = record["tagline"] as? String ?? ""
            // REM: unreadable (say, a step from a newer Legend), it falls back to the starting sequence.
            if let json = record["logon"] as? String,
               let logon = try? JSONDecoder().decode(LogonSettings.self, from: Data(json.utf8)) {
                info.logon = logon
            }
            if let json = record["menus"] as? String,
               let menus = try? JSONDecoder().decode(MenusConfig.self, from: Data(json.utf8)) {
                info.menus = menus
            }
            if let json = record["conferences"] as? String,
               let conferences = try? JSONDecoder().decode([Conference].self, from: Data(json.utf8)) {
                info.conferences = conferences
            }
            if let json = record["accessTable"] as? String,
               let table = try? JSONDecoder().decode(AccessTable.self, from: Data(json.utf8)) {
                info.table = table
            }
            return info
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    /// The Sysop saves the Co-Sysops and the table. Only the Sysop made the System record, so only the Sysop can change it.
    static func saveSystemInfo(_ info: SystemInfo) async throws {
        let record = try await board.record(for: systemID)
        record["coSysops"] = info.coSysops
        record["name"] = info.name
        record["sysopName"] = info.sysopName
        record["webAddress"] = info.webAddress
        record["shuttleText"] = info.shuttleText
        record["tagline"] = info.tagline
        record["accessTable"] = String(decoding: try JSONEncoder().encode(info.table), as: UTF8.self)
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// The Sysop saves the logon sequence. Its own save, so System Info's Save works before this field is deployed.
    static func saveLogon(_ logon: LogonSettings) async throws {
        let record = try await board.record(for: systemID)
        record["logon"] = String(decoding: try JSONEncoder().encode(logon), as: UTF8.self)
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// The Sysop saves the menus (Menu Editor). Its own save, like the logon sequence.
    static func saveMenus(_ menus: MenusConfig) async throws {
        let record = try await board.record(for: systemID)
        record["menus"] = String(decoding: try JSONEncoder().encode(menus), as: UTF8.self)
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// The Sysop saves the conferences. Its own save, like the menus.
    static func saveConferences(_ conferences: [Conference]) async throws {
        let record = try await board.record(for: systemID)
        record["conferences"] = String(decoding: try JSONEncoder().encode(conferences), as: UTF8.self)
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    private static func accessID(_ key: String) -> CKRecord.ID { CKRecord.ID(recordName: "access-\(key)") }

    /// What the Sysop has set for these callers. A record anyone else made is ignored.
    static func access(_ keys: [String], sysop: String, myKey: String) async throws -> [String: CallerAccess] {
        guard !keys.isEmpty else { return [:] }
        let found = try await board.records(for: keys.map(accessID))
        var result: [String: CallerAccess] = [:]
        for key in keys {
            guard case .success(let record)? = found[accessID(key)], creator(of: record, myKey: myKey) == sysop else { continue }
            result[key] = CallerAccess(level: (record["level"] as? Int) ?? 0,
                                       flags: record["flags"] as? [String] ?? [],
                                       title: record["title"] as? String ?? "",
                                       pardoned: record["pardoned"] as? Date)
        }
        return result
    }

    static func saveAccess(_ access: CallerAccess, for key: String) async throws {
        let record = CKRecord(recordType: "Access", recordID: accessID(key))
        record["level"] = access.level
        record["flags"] = access.flags.isEmpty ? nil : access.flags
        record["title"] = access.title
        record["pardoned"] = access.pardoned
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    // MARK: Bans

    private static func banID(_ caller: String, by officer: String) -> CKRecord.ID {
        CKRecord.ID(recordName: "ban-\(caller)-\(officer)")
    }

    /// The bans on these callers that still count: made by the Sysop or a Co-Sysop (checked by who wrote them),
    /// and not lifted by a later pardon from the Sysop.
    static func bans(on keys: [String], info: SystemInfo, access: [String: CallerAccess], myKey: String) async throws -> [String: [Ban]] {
        let officers = [info.sysop] + info.coSysops
        let ids = keys.flatMap { key in officers.map { banID(key, by: $0) } }
        guard !ids.isEmpty else { return [:] }
        let found = try await board.records(for: ids)
        var result: [String: [Ban]] = [:]
        for key in keys {
            for officer in officers {
                guard case .success(let record)? = found[banID(key, by: officer)],
                      creator(of: record, myKey: myKey) == officer else { continue }
                if let pardoned = access[key]?.pardoned, let made = record.creationDate, made <= pardoned { continue }
                result[key, default: []].append(Ban(caller: key, by: officer,
                                                    reason: record["reason"] as? String ?? "",
                                                    made: record.creationDate))
            }
        }
        return result
    }

    /// I ban a caller. One ban per officer per caller; banning again replaces the reason.
    static func ban(_ caller: String, reason: String, myKey: String) async throws {
        let record = CKRecord(recordType: "Ban", recordID: banID(caller, by: myKey))
        record["caller"] = caller
        record["reason"] = reason
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    /// I lift my own ban. (Only its maker can delete it; the Sysop lifts anyone's with a pardon.)
    static func liftBan(_ caller: String, myKey: String) async throws {
        do {
            _ = try await board.modifyRecords(saving: [], deleting: [banID(caller, by: myKey)])
        } catch let error as CKError where error.code == .unknownItem {
            return
        }
    }

    // MARK: Sysop mail (the Contact the Sysop form)

    struct SysopMail: Identifiable, Equatable {
        let id: String
        let from: String
        let replyTo: String
        let text: String
        let sent: Date?
        /// From the Suggestion Box rather than Contact the Sysop.
        var isSuggestion = false
    }

    /// Anyone, even a banned caller or someone not on the board, can write to the Sysop.
    /// REM: his word, 2026-10-30: "shuttle login needs a send an email to the sysop or a contact sysop form incase the
    /// user has been banned by a co sysop". It goes to the Sysop alone, so a Co-Sysop can't stand in its way.
    /// REM: his word, 2026-11-01: "suggestion boc on the main menu" · "yes build the suggestion box". A suggestion is the
    /// same letter with kind "suggestion", so it needs no new CloudKit field and lands in Sysop Mail with the others.
    static func sendSysopMail(from: String, replyTo: String, text: String, suggestion: Bool = false) async throws {
        let record = CKRecord(recordType: "SysopMail", recordID: CKRecord.ID(recordName: "mail-\(UUID().uuidString)"))
        record["kind"] = suggestion ? "suggestion" : "sysopmail"
        record["fromHandle"] = from
        record["replyTo"] = replyTo
        record["text"] = text
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    static func sysopMail() async throws -> [SysopMail] {
        let query = CKQuery(recordType: "SysopMail", predicate: NSPredicate(format: "kind IN %@", ["sysopmail", "suggestion"]))
        let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        return results.compactMap { id, result in
            guard let record = try? result.get() else { return nil }
            return SysopMail(id: id.recordName,
                             from: record["fromHandle"] as? String ?? "",
                             replyTo: record["replyTo"] as? String ?? "",
                             text: record["text"] as? String ?? "",
                             sent: record.creationDate,
                             isSuggestion: record["kind"] as? String == "suggestion")
        }
        .sorted { ($0.sent ?? .distantPast) > ($1.sent ?? .distantPast) }
    }

    // MARK: Board pictures (public, written by the Sysop)

    /// The Sysop's picture for a slot, or nil to use the one that ships with Legend.
    /// REM: anyone could create a record with this name, so it counts only when the Sysop made it (same as the survey).
    static func image(_ slot: BoardImageSlot, sysop: String, myKey: String) async throws -> Data? {
        do {
            let record = try await board.record(for: CKRecord.ID(recordName: slot.recordName))
            guard creator(of: record, myKey: myKey) == sysop,
                  let url = (record["image"] as? CKAsset)?.fileURL else { return nil }
            return try Data(contentsOf: url)
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    /// The Sysop sets a slot's picture.
    static func saveImage(_ slot: BoardImageSlot, _ data: Data) async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(slot.rawValue)-\(UUID().uuidString).png")
        try data.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let record = CKRecord(recordType: "BoardImage", recordID: CKRecord.ID(recordName: slot.recordName))
        record["image"] = CKAsset(fileURL: file)
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    /// Back to the picture that ships with Legend.
    static func clearImage(_ slot: BoardImageSlot) async throws {
        do {
            _ = try await board.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: slot.recordName)])
        } catch let error as CKError where error.code == .unknownItem {
            return
        }
    }

    // MARK: Media (public; the Sysop's System Media and Clip Art, each user's own My Media)

    /// One library's pictures, newest first, without the pictures themselves (those load one at a time).
    /// REM: System Media and Clip Art count only when the Sysop added them; My Media is only your own.
    static func media(_ library: MediaLibrary, sysop: String, myKey: String) async throws -> [MediaItem] {
        let query = CKQuery(recordType: "Media", predicate: NSPredicate(format: "library == %@", library.rawValue))
        let (results, _) = try await board.records(matching: query, desiredKeys: ["library", "title", "rule"],
                                                   resultsLimit: CKQueryOperation.maximumResults)
        let owner = library == .user ? myKey : sysop
        return results.compactMap { id, result -> MediaItem? in
            guard let record = try? result.get(), creator(of: record, myKey: myKey) == owner else { return nil }
            return MediaItem(id: id.recordName, library: library,
                             title: record["title"] as? String ?? "",
                             rule: record["rule"] as? String ?? "",
                             added: record.creationDate)
        }
        .sorted { ($0.added ?? .distantPast) > ($1.added ?? .distantPast) }
    }

    /// One media item's picture.
    static func mediaData(_ id: String) async throws -> Data? {
        let record = try await board.record(for: CKRecord.ID(recordName: id))
        guard let url = (record["picture"] as? CKAsset)?.fileURL else { return nil }
        return try Data(contentsOf: url)
    }

    /// Adds a picture to a library. Pass it through BoardImages.prepared first.
    static func addMedia(_ library: MediaLibrary, title: String, data: Data) async throws -> MediaItem {
        let id = "media-\(UUID().uuidString)"
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(id).png")
        try data.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let record = CKRecord(recordType: "Media", recordID: CKRecord.ID(recordName: id))
        record["library"] = library.rawValue
        record["kind"] = "picture"
        record["title"] = title
        record["picture"] = CKAsset(fileURL: file)
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        return MediaItem(id: id, library: library, title: title, rule: "", added: Date())
    }

    /// A media item's title and rule changed.
    static func updateMedia(_ item: MediaItem) async throws {
        let record = try await board.record(for: CKRecord.ID(recordName: item.id))
        record["title"] = item.title
        record["rule"] = item.rule
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    static func deleteMedia(_ id: String) async throws {
        _ = try await board.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: id)])
    }

    // MARK: Posts (each user's feed)

    /// REM: his words, 2026-11-01: "the 'feed' tab should exist as the users 'home page' what ever the user sees on
    /// their homepage in the feed is also shown on their public home page" · "if a user created a post it would
    /// automatically embed in the users feed" · "build the feed and profile two frames".
    struct Post: Identifiable, Equatable {
        let id: String
        let author: String
        let handle: String
        let text: String
        let posted: Date?
    }

    /// A user's posts, newest first. A post counts only if its author really made it (anyone can create a record).
    static func posts(by author: String, myKey: String) async throws -> [Post] {
        let query = CKQuery(recordType: "Post", predicate: NSPredicate(format: "author == %@", author))
        let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        return results.compactMap { id, result -> Post? in
            guard let record = try? result.get(), creator(of: record, myKey: myKey) == author else { return nil }
            return Post(id: id.recordName, author: author,
                        handle: record["handle"] as? String ?? "",
                        text: record["text"] as? String ?? "",
                        posted: record.creationDate)
        }
        .sorted { ($0.posted ?? .distantPast) > ($1.posted ?? .distantPast) }
    }

    /// I post to my own feed.
    static func post(_ text: String, handle: String, myKey: String) async throws {
        let record = CKRecord(recordType: "Post", recordID: CKRecord.ID(recordName: "post-\(UUID().uuidString)"))
        record["author"] = myKey
        record["handle"] = handle
        record["text"] = text
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    /// I delete one of my posts. (Only its maker can.)
    static func deletePost(_ id: String) async throws {
        _ = try await board.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: id)])
    }

    /// Every post by these authors, newest first. A post counts only if its author really made it.
    static func posts(byAny authors: [String], myKey: String) async throws -> [Post] {
        guard !authors.isEmpty else { return [] }
        let query = CKQuery(recordType: "Post", predicate: NSPredicate(format: "author IN %@", authors))
        let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        return results.compactMap { id, result -> Post? in
            guard let record = try? result.get(), let author = record["author"] as? String,
                  creator(of: record, myKey: myKey) == author else { return nil }
            return Post(id: id.recordName, author: author,
                        handle: record["handle"] as? String ?? "",
                        text: record["text"] as? String ?? "",
                        posted: record.creationDate)
        }
        .sorted { ($0.posted ?? .distantPast) > ($1.posted ?? .distantPast) }
    }

    // MARK: Friends engine (follows and blocks that both sides honor)

    /// REM: his words, 2026-11-02: "someone can follow you without a friend request BUT the app should notify the user
    /// so and so is following you that way you can follow them back ( mutual following is a friendship) or you can block
    /// them so you are dead to each other" · "friends mutually accepted each other so you can toggle your friend them but
    /// you dont want theie feed appearing in your feed" · "yes build it in legend first".
    /// One Follow record per follower and followee, made by the follower, so only the follower can change or end it.
    struct Follow: Equatable {
        let follower: String
        let followee: String
        /// The follower's switch: show the followee's posts in my personal feed.
        var showInFeed: Bool
    }

    private static func followID(_ follower: String, _ followee: String) -> CKRecord.ID {
        CKRecord.ID(recordName: "follow-\(follower)-\(followee)")
    }

    /// Who follows whom, on one side: `field` is "follower" (whom I follow) or "followee" (who follows me).
    static func follows(where field: String, is key: String, myKey: String) async throws -> [Follow] {
        let query = CKQuery(recordType: "Follow", predicate: NSPredicate(format: "%K == %@", field, key))
        let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        return results.compactMap { _, result -> Follow? in
            guard let record = try? result.get(),
                  let follower = record["follower"] as? String, let followee = record["followee"] as? String,
                  creator(of: record, myKey: myKey) == follower else { return nil }
            return Follow(follower: follower, followee: followee, showInFeed: (record["showInFeed"] as? Int ?? 1) == 1)
        }
    }

    /// I follow someone, or change whether their posts show in my feed.
    static func saveFollow(_ followee: String, showInFeed: Bool, myKey: String) async throws {
        let record = CKRecord(recordType: "Follow", recordID: followID(myKey, followee))
        record["follower"] = myKey
        record["followee"] = followee
        record["showInFeed"] = showInFeed ? 1 : 0
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    /// I stop following someone.
    static func unfollow(_ followee: String, myKey: String) async throws {
        do {
            _ = try await board.modifyRecords(saving: [], deleting: [followID(myKey, followee)])
        } catch let error as CKError where error.code == .unknownItem {
            return
        }
    }

    /// REM: his words, 2026-11-02: "block him so he wont see my feed and i wont see his feed, basically a block means
    /// james is dead to me". The private block list (Account.blocked) only hides them from ME; for them to lose me too,
    /// their app has to know. So a block also writes a public Hide record that their app reads. Nothing ever shows them
    /// they were blocked; they just stop seeing you. (Like the rest of the board, it's enforced by the app.)
    private static func hideID(_ blocker: String, _ blocked: String) -> CKRecord.ID {
        CKRecord.ID(recordName: "hide-\(blocker)-\(blocked)")
    }

    /// Hide records on one side: `field` is "blocker" (my blocks) or "blocked" (who blocked me).
    static func hides(where field: String, is key: String, myKey: String) async throws -> [(blocker: String, blocked: String)] {
        let query = CKQuery(recordType: "Hide", predicate: NSPredicate(format: "%K == %@", field, key))
        let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        return results.compactMap { _, result in
            guard let record = try? result.get(),
                  let blocker = record["blocker"] as? String, let blocked = record["blocked"] as? String,
                  creator(of: record, myKey: myKey) == blocker else { return nil }
            return (blocker, blocked)
        }
    }

    static func saveHide(_ blocked: String, myKey: String) async throws {
        let record = CKRecord(recordType: "Hide", recordID: hideID(myKey, blocked))
        record["blocker"] = myKey
        record["blocked"] = blocked
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    static func deleteHide(_ blocked: String, myKey: String) async throws {
        do {
            _ = try await board.modifyRecords(saving: [], deleting: [hideID(myKey, blocked)])
        } catch let error as CKError where error.code == .unknownItem {
            return
        }
    }

    // MARK: Link tree (the board is the trunk; every user has two branches)

    /// REM: his words, 2026-11-01: "the trunk of the tree is legen app and branches are the users and everyone can
    /// contribute to the tree" · "each user gets two branchs one branch is public outside of the board and the other is
    /// private within the boards users and if its private private then the user doesnt post to the link tree" ·
    /// "yes build the link tree". One record per branch; its links are a JSON list.
    struct LinkItem: Codable, Hashable, Identifiable {
        var id = UUID()
        var title: String
        var url: String
    }

    enum BranchSide: String, CaseIterable {
        /// The Sysop's links: the board's own.
        case trunk
        /// Shareable outside the board.
        case `public`
        /// Seen only by the board's users.
        case board
    }

    struct LinkBranch: Identifiable, Equatable {
        var id: String { "\(side.rawValue)-\(owner)" }
        let owner: String
        let handle: String
        let side: BranchSide
        let links: [LinkItem]
    }

    private static func branchID(_ side: BranchSide, _ owner: String) -> CKRecord.ID {
        CKRecord.ID(recordName: "branch-\(side.rawValue)-\(owner)")
    }

    /// The whole tree. A branch counts only if its owner made it; the trunk only if the Sysop made it.
    static func linkTree(sysop: String?, myKey: String) async throws -> [LinkBranch] {
        let query = CKQuery(recordType: "LinkBranch",
                            predicate: NSPredicate(format: "side IN %@", BranchSide.allCases.map(\.rawValue)))
        let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        return results.compactMap { _, result -> LinkBranch? in
            guard let record = try? result.get(),
                  let side = (record["side"] as? String).flatMap(BranchSide.init(rawValue:)),
                  let owner = record["owner"] as? String,
                  creator(of: record, myKey: myKey) == owner,
                  side != .trunk || owner == sysop else { return nil }
            let links = (record["links"] as? String)
                .flatMap { try? JSONDecoder().decode([LinkItem].self, from: Data($0.utf8)) } ?? []
            return LinkBranch(owner: owner, handle: record["handle"] as? String ?? "", side: side, links: links)
        }
    }

    /// I save one of my branches (the Sysop also saves the trunk).
    static func saveBranch(_ side: BranchSide, links: [LinkItem], handle: String, myKey: String) async throws {
        let record = CKRecord(recordType: "LinkBranch", recordID: branchID(side, myKey))
        record["owner"] = myKey
        record["side"] = side.rawValue
        record["handle"] = handle
        record["links"] = String(decoding: try JSONEncoder().encode(links), as: UTF8.self)
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    // MARK: Blocks (private: only you know who you've blocked)

    /// REM: his word, 2026-10-31: "add report and block for users". A block lives on your own Account record in the
    /// private database, so the person you block is never told and nobody else can see it.
    /// REM: every screen that shows other users' words (User List now; mail and message bases when they're built)
    /// must hide anyone in `Session.hidden` (my blocks plus anyone who blocked me).
    static func myBlocks() async throws -> [String] {
        do {
            let record = try await mine.record(for: CKRecord.ID(recordName: "account"))
            return record["blocked"] as? [String] ?? []
        } catch let error as CKError where error.code == .unknownItem {
            return []
        }
    }

    static func saveBlocks(_ keys: [String]) async throws {
        let id = CKRecord.ID(recordName: "account")
        let record = (try? await mine.record(for: id)) ?? CKRecord(recordType: "Account", recordID: id)
        record["blocked"] = keys.isEmpty ? nil : keys
        _ = try await mine.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    // MARK: Reports (to the Sysop)

    struct Report: Identifiable, Equatable {
        let id: String
        let reported: String
        let reportedHandle: String
        let from: String
        let reason: String
        let sent: Date?
    }

    /// A user reports another user. It goes to the Sysop alone, like Contact the Sysop, so a Co-Sysop who is
    /// reported can't stand in its way.
    static func sendReport(on reported: Caller, from: String, reason: String) async throws {
        let record = CKRecord(recordType: "Report", recordID: CKRecord.ID(recordName: "report-\(UUID().uuidString)"))
        record["kind"] = "report"
        record["reported"] = reported.id
        record["reportedHandle"] = reported.handle
        record["fromHandle"] = from
        record["reason"] = reason
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    static func reports() async throws -> [Report] {
        let query = CKQuery(recordType: "Report", predicate: NSPredicate(format: "kind == %@", "report"))
        let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        return results.compactMap { id, result in
            guard let record = try? result.get() else { return nil }
            return Report(id: id.recordName,
                          reported: record["reported"] as? String ?? "",
                          reportedHandle: record["reportedHandle"] as? String ?? "",
                          from: record["fromHandle"] as? String ?? "",
                          reason: record["reason"] as? String ?? "",
                          sent: record.creationDate)
        }
        .sorted { ($0.sent ?? .distantPast) > ($1.sent ?? .distantPast) }
    }

    // MARK: Errors

    /// A plain sentence for whatever CloudKit said.
    static func explain(_ error: Error) -> String {
        guard let error = error as? CKError else { return error.localizedDescription }
        switch error.code {
        case .notAuthenticated:
            return "Sign in to iCloud in the Settings app, then try again."
        case .networkUnavailable, .networkFailure:
            return "No connection to iCloud. Check Wi-Fi or cellular, then try again."
        default:
            return error.localizedDescription
        }
    }
}
