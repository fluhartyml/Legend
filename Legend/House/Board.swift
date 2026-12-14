//
//  Board.swift
//  Legend
//
//  The board's storage: CloudKit, container iCloud.com.accountability.dailyrepcrew (Rep Crew's). Written fresh, nothing from Rep Crew.
//  REM: Merge blueprint 0.3 (G-001, B-002), approved 2026-11-26 via Grok: "Michael approved the Legend Merge Blueprint".
//  Was iCloud.com.sandbox.playground. Old sandbox test data stays behind, clean start (blueprint Q2, his 11-09:
//  "i dont want to have to make them in icloud sandbox and then have to make them in icloud repcrew all over again").
//  ⚠️ The FIRST account to save "system" in this container becomes Sysop (SECURITY-AUDIT C3): Michael signs in first.
//  REM: Every board type here is a name Rep Crew never uses, so nothing the board adds shows in Smitty's app
//  (his 2026-11-26 7:11 PM: "If it's added it better not be seen by smittrys group"). The one clash, Report, is
//  renamed BoardReport (blueprint 0.2): Rep Crew's Report has a different shape and Smitty's stay untouched.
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
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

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
    /// The ZIP came from the phone's location (not typed): lifts them to level 13 (Earned.located).
    var zipVerified = false
    /// Their feed: public (anyone on the system) or private (friends only).
    /// REM: his words, 2026-11-02: "your feed is public or private public to anyone with the app private to only your
    /// friends" · "private means friends only because private my eyes only you might as well not have a feed".
    var feedPrivate = false
    /// Their email, only when they chose Settings → Show my email. Nil = kept private (the Account record holds it).
    var publicEmail: String? = nil
    /// Incognito: left off "Online Now" (still on Last Callers). Seen by whoever passes See Incognito (Security Levels).
    /// REM: his word, 2026-11-02: "add incognito mode but it has to have a flag permission from the sysop OR a high
    /// enough ACS level above acs 60" · "that acs lefel can be changed in the security levels" · "incognito can show up in
    /// the last callers list but does not show up in the \"online now\" list".
    var incognito = false
    /// The phone number or email they take FaceTime and iMessage on, only if they chose to list it (Settings).
    /// REM: his feedback, build 56 (2026-11-02): "I want FaceTime user directories of something here" → "build both and
    /// include imessage".
    var contactAddress: String? = nil
    /// REM: Amber 03.008 (LOCKED), his words: "Crew members should only see one unless they opt in for both". Other crew
    /// members see the user name only; the real name stays with the head coach (to validate the application) unless this
    /// switch, Settings -> Show my real name, is on. Off until they turn it on.
    /// REM: his words, 2026-12-13: "Cant you use rep crews schema?" It rides as the word "shareRealName" in the Caller's
    /// REM: existing flags list (Rep Crew's deployed Production schema already has it), so no new CloudKit field.
    var sharesRealName = false
    static let shareRealNameFlag = "shareRealName"
    /// The real name as another crew member may see it: empty unless they chose to share it.
    var publicRealName: String { sharesRealName ? realName : "" }
    // REM: Amber 03.008, Michael Dec 14: "Its a security patch." The plain realName field on the public Caller record is the SHARE
    // REM: field: it holds the name only when shareRealName is on and is empty otherwise. The whole name always lives sealed to
    // REM: the owner, the head coach and each coach inside LegendPrivate (LegendProfile.swift). His word: "Rep crew should have a real
    // REM: name feild" - so the field stays in the schema (no CloudKit change, nothing deployed to Production).
    /// What goes into the public realName field.
    var storedRealName: String { sharesRealName ? realName : "" }
}

enum Board {
    static let containerID = "iCloud.com.accountability.dailyrepcrew"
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

    /// Saves a verified address as your email (EmailVerification.swift: a changed email is verified again, his 11-14).
    static func setMyEmail(_ email: String) async throws {
        let id = CKRecord.ID(recordName: "account")
        let record = (try? await mine.record(for: id)) ?? CKRecord(recordType: "Account", recordID: id)
        record["email"] = email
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
        record["realName"] = caller.storedRealName
        // REM: "kind" exists only so the Sysop can search for callers; CloudKit can't list a record type without a field to ask on.
        record["kind"] = "caller"
        // REM: Amber 03.008: the share-my-real-name word rides along with the survey flags, so saving never drops it.
        let stored = caller.flags + (caller.sharesRealName ? [Caller.shareRealNameFlag] : [])
        if !stored.isEmpty { record["flags"] = stored }
        if !caller.answers.isEmpty, let json = try? JSONEncoder().encode(caller.answers) {
            record["answers"] = String(decoding: json, as: UTF8.self)
        }
        // REM: written only when there's a place to keep, or one to clear (a key left unset keeps its old value).
        // Never on a plain application, so applying works even before the field is deployed to production.
        if caller.surveyLeftAt != nil || clearingSurveyPlace { record["surveyLeftAt"] = caller.surveyLeftAt?.uuidString }
        // REM: same reason: written only once there's something in it.
        if !caller.surveysTaken.isEmpty { record["surveysTaken"] = caller.surveysTaken }
        if caller.zip != nil || clearingZip {
            record["zip"] = caller.zip
            record["zipVerified"] = caller.zipVerified ? 1 : 0
        }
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
                      flags: (record["flags"] as? [String] ?? []).filter(SurveyFlag.isValid),
                      answers: answers,
                      surveyLeftAt: (record["surveyLeftAt"] as? String).flatMap(UUID.init(uuidString:)),
                      surveysTaken: record["surveysTaken"] as? [String] ?? [],
                      zip: record["zip"] as? String,
                      zipVerified: (record["zipVerified"] as? Int ?? 0) == 1,
                      feedPrivate: (record["feedPrivate"] as? Int ?? 0) == 1,
                      publicEmail: record["publicEmail"] as? String,
                      incognito: (record["incognito"] as? Int ?? 0) == 1,
                      contactAddress: record["contactAddress"] as? String,
                      sharesRealName: (record["flags"] as? [String] ?? []).contains(Caller.shareRealNameFlag))
    }

    /// Settings -> Show my real name. Adds or removes the word "shareRealName" in the flags list and leaves every other
    /// flag (survey flags) exactly as it was. Off (not in the list) is the default.
    static func saveShareRealName(_ on: Bool, myKey: String, realName: String) async throws {
        let record = try await board.record(for: callerID(myKey))
        // The share field is filled only while sharing is on (03.008 security patch).
        if on, !realName.isEmpty { record["realName"] = realName } else if !on { record["realName"] = "" }
        var flags = (record["flags"] as? [String] ?? []).filter { $0 != Caller.shareRealNameFlag }
        if on { flags.append(Caller.shareRealNameFlag) }
        record["flags"] = flags.isEmpty ? nil : flags
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// Empties the public realName field (the name stays sealed): the launch clean-up for a member who is not sharing.
    static func clearPlainRealName(myKey: String) async throws {
        let record = try await board.record(for: callerID(myKey))
        record["realName"] = ""
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// I make my feed public or private. Its own save, so other saves work before this field is deployed.
    static func saveFeedPrivate(_ on: Bool, myKey: String) async throws {
        let record = try await board.record(for: callerID(myKey))
        record["feedPrivate"] = on ? 1 : 0
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// Settings → Show my email: puts the email on my public Caller record, or takes it off. Its own save (new field).
    static func savePublicEmail(_ email: String?, myKey: String) async throws {
        let record = try await board.record(for: callerID(myKey))
        record["publicEmail"] = email
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// Settings → FaceTime and iMessage: list my address in the Comms directory, or take it off (nil). New field.
    static func saveContactAddress(_ address: String?, myKey: String) async throws {
        let record = try await board.record(for: callerID(myKey))
        record["contactAddress"] = address
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    // MARK: Community Notes
    // REM: his words, 2026-11-02: "community notes? is that a possibility?" → "yes build it moderators too". Like X's,
    // but a small board can't use X's "people who usually disagree" math, so a note shows once it has `noteThreshold`
    // Helpful ratings and more Helpful than Not helpful. A moderator (Security Levels → Moderate Community Notes) can
    // approve it straight away or remove it. Records: Note (post, author, text, posted), NoteRating (note, rater,
    // helpful), NoteDecision (note, moderator, decision). Each counts only if its creator really is who it names.

    static let noteThreshold = 3

    enum NoteDecision: String { case approve, remove }

    struct CommunityNote: Identifiable, Equatable {
        let id: String
        let post: String
        let author: String
        let text: String
        let posted: Date
        var helpful: Set<String> = []
        var notHelpful: Set<String> = []
        var decision: NoteDecision?

        var isShown: Bool {
            switch decision {
            case .approve: return true
            case .remove: return false
            case nil: return helpful.count >= Board.noteThreshold && helpful.count > notHelpful.count
            }
        }
    }

    /// Notes on these posts, by post id, with their ratings and the latest decision from a real moderator.
    static func notes(forPosts posts: [String], info: SystemInfo, myKey: String) async throws -> [String: [CommunityNote]] {
        guard !posts.isEmpty else { return [:] }
        let (noteResults, _) = try await board.records(matching: CKQuery(recordType: "Note", predicate: NSPredicate(format: "post IN %@", posts)),
                                                       resultsLimit: CKQueryOperation.maximumResults)
        var notes: [String: CommunityNote] = [:]
        for (id, result) in noteResults {
            guard let record = try? result.get(), let author = record["author"] as? String, let post = record["post"] as? String,
                  creator(of: record, myKey: myKey) == author else { continue }
            notes[id.recordName] = CommunityNote(id: id.recordName, post: post, author: author, text: record["text"] as? String ?? "",
                                                 posted: record["posted"] as? Date ?? .distantPast)
        }
        guard !notes.isEmpty else { return [:] }
        let ids = Array(notes.keys)
        let (ratingResults, _) = try await board.records(matching: CKQuery(recordType: "NoteRating", predicate: NSPredicate(format: "note IN %@", ids)),
                                                         resultsLimit: CKQueryOperation.maximumResults)
        for (_, result) in ratingResults {
            guard let record = try? result.get(), let note = record["note"] as? String, let rater = record["rater"] as? String,
                  creator(of: record, myKey: myKey) == rater, notes[note] != nil, notes[note]?.author != rater else { continue }
            if (record["helpful"] as? Int ?? 0) == 1 { notes[note]?.helpful.insert(rater) } else { notes[note]?.notHelpful.insert(rater) }
        }
        let (decisionResults, _) = try await board.records(matching: CKQuery(recordType: "NoteDecision", predicate: NSPredicate(format: "note IN %@", ids)),
                                                           resultsLimit: CKQueryOperation.maximumResults)
        var decisions: [(note: String, by: String, decision: NoteDecision, made: Date)] = []
        for (_, result) in decisionResults {
            guard let record = try? result.get(), let note = record["note"] as? String, let by = record["moderator"] as? String,
                  creator(of: record, myKey: myKey) == by, let decision = NoteDecision(rawValue: record["decision"] as? String ?? "")
            else { continue }
            decisions.append((note, by, decision, record.modificationDate ?? .distantPast))
        }
        if !decisions.isEmpty {
            let mods = Array(Set(decisions.map(\.by)))
            let access = try await Board.access(mods, sysop: info.sysop, myKey: myKey)
            let rule = info.table.access(.moderateNotes)
            func trusted(_ key: String) -> Bool {
                if info.isOfficer(key) { return true }
                guard let set = access[key] else { return false }
                return rule.allows(level: set.level, flags: Set(set.flags))
            }
            for d in decisions.sorted(by: { $0.made < $1.made }) where trusted(d.by) { notes[d.note]?.decision = d.decision }
        }
        return Dictionary(grouping: notes.values, by: \.post).mapValues { $0.sorted { $0.posted < $1.posted } }
    }

    /// Requests for a note on a post someone else wrote: post id → who asked.
    /// REM: his question, 2026-11-02: "should a user be able to flag a post requesting community notes on a post they have
    /// seen but didnt post?" → "build both".
    static func noteRequests(myKey: String) async throws -> [String: Set<String>] {
        let query = CKQuery(recordType: "NoteRequest", predicate: NSPredicate(format: "kind == %@", "request"))
        let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        var out: [String: Set<String>] = [:]
        for (_, result) in results {
            guard let record = try? result.get(), let post = record["post"] as? String, let by = record["requester"] as? String,
                  creator(of: record, myKey: myKey) == by else { continue }
            out[post, default: []].insert(by)
        }
        return out
    }

    /// I ask for a note on a post (true), or take my request back (false).
    static func requestNote(on post: String, _ on: Bool, myKey: String) async throws {
        let id = CKRecord.ID(recordName: "noterequest-\(post)-\(myKey)")
        guard on else {
            do { _ = try await board.modifyRecords(saving: [], deleting: [id]) } catch let error as CKError where error.code == .unknownItem {}
            return
        }
        let record = CKRecord(recordType: "NoteRequest", recordID: id)
        record["kind"] = "request"
        record["post"] = post
        record["requester"] = myKey
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    /// Posts by id (for the Community Notes Requested list). A post counts only if its author made it.
    static func posts(ids: [String], myKey: String) async throws -> [Post] {
        guard !ids.isEmpty else { return [] }
        let results = try await board.records(for: ids.map { CKRecord.ID(recordName: $0) })
        let found = results.compactMap { _, result -> Post? in
            guard let record = try? result.get() else { return nil }
            return post(from: record, myKey: myKey)
        }
        .sorted { ($0.posted ?? .distantPast) > ($1.posted ?? .distantPast) }
        return await ContentFilter.screened(found)   // REM: A-269: Apple's on-device picture check (ContentFilter.swift): a flagged picture isn't shown.
    }

    static func writeNote(_ text: String, on post: String, myKey: String) async throws {
        let record = CKRecord(recordType: "Note", recordID: CKRecord.ID(recordName: "note-\(UUID().uuidString)"))
        record["post"] = post
        record["author"] = myKey
        record["text"] = text
        record["posted"] = Date()
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    static func deleteNote(_ id: String) async throws {
        _ = try await board.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: id)])
    }

    /// My rating of a note: true Helpful, false Not helpful, nil takes it back.
    static func rateNote(_ note: String, helpful: Bool?, myKey: String) async throws {
        let id = CKRecord.ID(recordName: "rating-\(note)-\(myKey)")
        guard let helpful else {
            do { _ = try await board.modifyRecords(saving: [], deleting: [id]) } catch let error as CKError where error.code == .unknownItem {}
            return
        }
        let record = (try? await board.record(for: id)) ?? CKRecord(recordType: "NoteRating", recordID: id)
        record["note"] = note
        record["rater"] = myKey
        record["helpful"] = helpful ? 1 : 0
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    /// A moderator approves or removes a note; nil clears this moderator's decision.
    static func decideNote(_ note: String, _ decision: NoteDecision?, myKey: String) async throws {
        let id = CKRecord.ID(recordName: "notedecision-\(note)-\(myKey)")
        guard let decision else {
            do { _ = try await board.modifyRecords(saving: [], deleting: [id]) } catch let error as CKError where error.code == .unknownItem {}
            return
        }
        let record = (try? await board.record(for: id)) ?? CKRecord(recordType: "NoteDecision", recordID: id)
        record["note"] = note
        record["moderator"] = myKey
        record["decision"] = decision.rawValue
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    // MARK: Teleconference (Comms → the board's live chat room)
    // REM: his feedback, build 56 (2026-11-02): "Can legend app have an IRC or realtime chat feature?" → "build both".
    // One ChatLine record per line. Lines from the last 24 hours show; a line counts only if its author made it.

    struct ChatLine: Identifiable, Equatable {
        let id: String
        let author: String
        let handle: String
        let text: String
        let posted: Date
    }

    static func chatLines(since: Date, myKey: String) async throws -> [ChatLine] {
        let query = CKQuery(recordType: "ChatLine", predicate: NSPredicate(format: "room == %@ AND posted > %@", "main", since as NSDate))
        let (results, _) = try await board.records(matching: query, resultsLimit: 200)
        return results.compactMap { id, result -> ChatLine? in
            guard let record = try? result.get(), let author = record["author"] as? String,
                  creator(of: record, myKey: myKey) == author else { return nil }
            return ChatLine(id: id.recordName, author: author, handle: record["handle"] as? String ?? "",
                            text: record["text"] as? String ?? "", posted: record["posted"] as? Date ?? .distantPast)
        }
        .sorted { $0.posted < $1.posted }
    }

    static func sayInChat(_ text: String, handle: String, myKey: String) async throws {
        let record = CKRecord(recordType: "ChatLine", recordID: CKRecord.ID(recordName: "chat-\(UUID().uuidString)"))
        record["room"] = "main"
        record["author"] = myKey
        record["handle"] = handle
        record["text"] = text
        record["posted"] = Date()
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    /// Settings → Incognito. Its own save (new field).
    static func saveIncognito(_ on: Bool, myKey: String) async throws {
        let record = try await board.record(for: callerID(myKey))
        record["incognito"] = on ? 1 : 0
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// Settings → Notifications: iCloud tells this device when someone new follows me (a Follow record naming me).
    static func setFollowerAlerts(_ on: Bool, myKey: String) async throws {
        let id = "followers-\(myKey)"
        if on {
            let subscription = CKQuerySubscription(recordType: "Follow", predicate: NSPredicate(format: "followee == %@", myKey),
                                                   subscriptionID: id, options: [.firesOnRecordCreation])
            let info = CKSubscription.NotificationInfo()
            #if !os(tvOS)
            info.title = "Rep Crew Accountability"
            info.alertBody = "Someone new is following you."
            info.soundName = "default"
            #endif
            subscription.notificationInfo = info
            _ = try await board.modifySubscriptions(saving: [subscription], deleting: [])
        } else {
            do {
                _ = try await board.modifySubscriptions(saving: [], deleting: [id])
            } catch let error as CKError where error.code == .unknownItem {
                return
            }
        }
    }

    // MARK: Last Callers and Online Now
    // REM: his words, 2026-11-02: "incognito can show up in the last callers list but does not show up in the \"online
    // now\" list" · "build last callers and online now". One Presence record per caller ("presence-<key>"), written only by
    // that caller: when they last logged on, when their app was last open on the board, and whether they're on now.

    struct Presence: Equatable {
        var lastLogon: Date?
        var lastSeen: Date?
        var online = false
        /// The caller's own words for Online Now ("grumpy today", "up for a FaceTime"). Empty = none.
        /// REM: his words, 2026-11-02: "the online now should have a user defined user status so if they feel grumpy they
        /// can say so or if they want to facetime they can list it or if they dont want to be disturbed they can type it
        /// but we wont encourage \"do not disturbe\"". So the examples never suggest it.
        var status = ""
        /// On now: says so, and was seen in the last 5 minutes (an app swiped closed can't say goodbye).
        var isOnline: Bool { online && (lastSeen.map { Date().timeIntervalSince($0) < 300 } ?? false) }
        /// Not on now, but seen in the last hour. REM: his words, 2026-11-02: "theu wont be using legend to chat only to
        /// see if they were \"online recently\"" (no Away state: on a phone everyone would always be away) · "yes build it".
        var isRecent: Bool { !isOnline && (lastSeen.map { Date().timeIntervalSince($0) < 3600 } ?? false) }
    }

    private static func presenceID(_ key: String) -> CKRecord.ID { CKRecord.ID(recordName: "presence-\(key)") }

    /// I'm here (or gone). `logon` also stamps a new call for Last Callers.
    static func savePresence(online: Bool, logon: Bool = false, myKey: String) async throws {
        let id = presenceID(myKey)
        let record = (try? await board.record(for: id)) ?? CKRecord(recordType: "Presence", recordID: id)
        record["caller"] = myKey
        record["lastSeen"] = Date()
        record["online"] = online ? 1 : 0
        if logon { record["lastLogon"] = Date() }
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// My Online Now status (empty clears it).
    static func saveStatus(_ status: String, myKey: String) async throws {
        let id = presenceID(myKey)
        let record = (try? await board.record(for: id)) ?? CKRecord(recordType: "Presence", recordID: id)
        record["caller"] = myKey
        record["status"] = status
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// Presence for these callers, by key. Read by record name, so no index is needed.
    static func presences(_ keys: [String]) async throws -> [String: Presence] {
        guard !keys.isEmpty else { return [:] }
        let results = try await board.records(for: keys.map(presenceID))
        var out: [String: Presence] = [:]
        for (id, result) in results {
            guard let record = try? result.get() else { continue }
            out[String(id.recordName.dropFirst("presence-".count))] =
                Presence(lastLogon: record["lastLogon"] as? Date, lastSeen: record["lastSeen"] as? Date,
                         online: (record["online"] as? Int ?? 0) == 1, status: record["status"] as? String ?? "")
        }
        return out
    }

    /// I change my handle and real name (edit in place on my own profile).
    static func saveName(handle: String, realName: String, shares: Bool, myKey: String) async throws {
        let record = try await board.record(for: callerID(myKey))
        record["handle"] = handle
        record["realName"] = shares ? realName : ""
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    // MARK: New user survey (public, written by the Sysop)

    private static let surveyID = CKRecord.ID(recordName: "survey")

    /// What Legend puts surveys to. The module stores the keys; Legend names them.
    static let newUserUse = SurveyUse(key: "newUser", label: "New crew members")
    /// REM: his build 18 note, refined 2026-11-01: "If new user survey, or any survey, is set \"all users\" new and old
    /// that havnt taken it get it in their next login routine".
    static let allUsersUse = SurveyUse(key: "allUsers", label: "All crew members")
    /// REM: amber 03.013 (LOCKED): the "What do you enjoy?" questions on the setup screens are a survey the Head Coach can edit.
    static let enjoyUse = SurveyUse(key: "enjoy", label: "What do you enjoy? (setup)")
    static let surveyUses = [newUserUse, allUsersUse, enjoyUse]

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
                let saved = SavedSurvey(title: "New Crew Member Survey", saved: record.modificationDate ?? Date(), survey: single)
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
        // REM: once the console's Security Roles lock System CREATE to the Sysop (security fix C3, his yes 2026-11-03),
        // every later applicant gets "not allowed" instead of "seat taken". Both mean the seat is someone else's,
        // so neither may throw — a throw here would break new-user sign-up.
        let saved: [CKRecord.ID: Result<CKRecord, Error>]
        do {
            (saved, _) = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged)
        } catch let error as CKError where error.code == .permissionFailure {
            return false
        }
        switch saved[systemID] {
        case .success: return true
        case .failure(let error as CKError) where error.code == .serverRecordChanged || error.code == .permissionFailure: return false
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
        /// The writer's caller key (amber 100: the sender's name opens their profile). Empty when unknown.
        var fromKey = ""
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
                             isSuggestion: record["kind"] as? String == "suggestion",
                             fromKey: record.creatorUserRecordID.map { $0.recordName == CKCurrentUserDefaultName ? "" : $0.recordName } ?? "")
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
            return try await ContentFilter.screened(Data(contentsOf: url))   // REM: A-269: Apple's on-device picture check (ContentFilter.swift): a flagged picture isn't shown.
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    /// The Sysop sets a slot's picture.
    static func saveImage(_ slot: BoardImageSlot, _ data: Data) async throws {
        try await ContentFilter.check(data)   // REM: A-269: Apple's on-device picture check (ContentFilter.swift): a flagged picture can't be posted.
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

    // MARK: Conference pictures (amber 281)
    // REM: Rep Crew's group banner and avatar (e97e449) on Legend's Conferences ("groups are conferences", his word 11-08).
    // REM: BoardImage records named "conf-banner-<id>" / "conf-avatar-<id>": an existing type, no iCloud schema change.
    // REM: Only the Sysop makes conferences, so a picture counts only when the Sysop made it (same as the board's own).

    static func conferenceImage(_ recordName: String, sysop: String, myKey: String) async -> Data? {
        guard let record = try? await board.record(for: CKRecord.ID(recordName: recordName)),
              creator(of: record, myKey: myKey) == sysop,
              let url = (record["image"] as? CKAsset)?.fileURL else { return nil }
        return await ContentFilter.screened(try? Data(contentsOf: url))   // REM: A-269: Apple's on-device picture check (ContentFilter.swift): a flagged picture isn't shown.
    }

    /// The Sysop sets (or, with nil, removes) a conference picture. Pass it through BoardImages.prepared first.
    static func saveConferenceImage(_ recordName: String, _ data: Data?) async throws {
        let id = CKRecord.ID(recordName: recordName)
        guard let data else {
            do { _ = try await board.modifyRecords(saving: [], deleting: [id]) } catch let error as CKError where error.code == .unknownItem {}
            return
        }
        try await ContentFilter.check(data)   // REM: A-269: Apple's on-device picture check (ContentFilter.swift): a flagged picture can't be posted.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(recordName)-\(UUID().uuidString).png")
        try data.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let record = (try? await board.record(for: id)) ?? CKRecord(recordType: "BoardImage", recordID: id)
        record["image"] = CKAsset(fileURL: file)
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    // MARK: Asking to join a conference (amber 281 part 2)
    // REM: Rep Crew's "both invite and ask to join" (2026-10-29) on Legend's Conferences. A request is a SysopMail of kind
    // REM: "join" (existing type and fields, no schema change): the conference's ID in its text, the asker is whoever made
    // REM: it. Sysop Mail's own list reads only its two kinds, so requests don't crowd it; the Conference Menu shows them.

    struct ConferenceRequest: Identifiable, Equatable {
        let id: String
        let conferenceID: String
        let fromKey: String
        let handle: String
        let sent: Date?
    }

    static func askToJoin(_ conferenceID: UUID, handle: String) async throws {
        let record = CKRecord(recordType: "SysopMail", recordID: CKRecord.ID(recordName: "join-\(UUID().uuidString)"))
        record["kind"] = "join"
        record["fromHandle"] = handle
        record["replyTo"] = ""
        record["text"] = conferenceID.uuidString
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    /// Every request to join a conference, newest first, each with who really made it.
    static func conferenceRequests(myKey: String) async throws -> [ConferenceRequest] {
        let query = CKQuery(recordType: "SysopMail", predicate: NSPredicate(format: "kind == %@", "join"))
        let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        return results.compactMap { id, result -> ConferenceRequest? in
            guard let record = try? result.get(), let from = creator(of: record, myKey: myKey),
                  let conference = record["text"] as? String else { return nil }
            return ConferenceRequest(id: id.recordName, conferenceID: conference, fromKey: from,
                                     handle: record["fromHandle"] as? String ?? "", sent: record.creationDate)
        }
        .sorted { ($0.sent ?? .distantPast) > ($1.sent ?? .distantPast) }
    }

    // MARK: Member groups and joining (B-101.2–101.4, Legend 202)
    // REM: his words 2026-11-13: "they should not be automatically entered in the group without their asking to be in it
    // REM: first" · "any member can start a group that is verified and has had aproval by a coach after they have made the
    // REM: group" · "it goes into a queue to get any coach approval" · "it also tells the maker of the group it is pending
    // REM: coach approval so they dont think its broken". Locked 2026-11-06 as B-101.2–101.4 (amber sheet).
    // REM: Like Ask to Join, each is a SysopMail of its own kind (existing type and fields, so no schema change):
    // REM:   "group"   a member's group: text = the Conference as JSON; whoever made the record is its moderator.
    // REM:   "groupok" a coach approved it: text = the group's ID, name and about it approved (a later rename re-queues it).
    // REM:   "groupno" a coach declined it: text = the group's ID, then the reason.
    // REM:   "joined"  you tapped Join: text = the group's ID. Leave deletes it. Only your own counts for you.
    // REM: Every app checks who really made each record (creator), the same way bans and Ask to Join are checked.

    struct GroupMail: Identifiable, Equatable {
        let id: String
        let kind: String
        let text: String
        let fromKey: String
        let handle: String
        let sent: Date?
        /// Last saved (a moderator's edit changes it).
        let changed: Date?
    }

    // REM: B-101.3 / 101.4 (Legend, his "yes build them in legend" 2026-11-14), same SysopMail type, no schema change:
    // REM:   "baton"        the moderator offers the role: text = group ID, then the member's key (empty = offer withdrawn).
    // REM:   "batonok"      that member accepts: text = group ID, then the offer's record name. Only then does it pass.
    // REM:   "comod"        the moderator adds or removes a co-moderator: text = group ID, key, "on" or "off".
    // REM:   "nothanks"     an invited member says No Thanks: text = group ID, then "block" (no more invites) or "once".
    // REM:   "groupreport"  anyone reports a group: text = group ID, then the reason. Coaches see it in their queue.
    // REM:   "groupsuspend" a coach suspends or restores a group: text = group ID, then "on" or "off".
    static let groupMailKinds = ["group", "groupok", "groupno", "joined", "join",
                                 "baton", "batonok", "comod", "nothanks", "groupreport", "groupsuspend"]

    /// Every member-group record of these kinds, each with who really made it.
    static func groupMail(myKey: String, kinds: [String] = groupMailKinds) async throws -> [GroupMail] {
        var all: [GroupMail] = []
        for kind in kinds {
            let query = CKQuery(recordType: "SysopMail", predicate: NSPredicate(format: "kind == %@", kind))
            let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
            all += results.compactMap { id, result -> GroupMail? in
                guard let record = try? result.get(), let from = creator(of: record, myKey: myKey) else { return nil }
                return GroupMail(id: id.recordName, kind: kind, text: record["text"] as? String ?? "", fromKey: from,
                                 handle: record["fromHandle"] as? String ?? "", sent: record.creationDate,
                                 changed: record.modificationDate ?? record.creationDate)
            }
        }
        return all
    }

    /// Save one (a new record, or your own one replaced).
    static func saveGroupMail(_ recordName: String, kind: String, text: String, handle: String) async throws {
        let id = CKRecord.ID(recordName: recordName)
        let record = (try? await board.record(for: id)) ?? CKRecord(recordType: "SysopMail", recordID: id)
        record["kind"] = kind
        record["fromHandle"] = handle
        record["replyTo"] = ""
        record["text"] = text
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    /// Remove one of your own (Leave a group, withdraw a pending group).
    static func deleteGroupMail(_ recordName: String) async throws {
        do {
            _ = try await board.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: recordName)])
        } catch let error as CKError where error.code == .unknownItem {}
    }

    // MARK: Media (public; the Sysop's System Media and Clip Art, each user's own My Media)

    /// One library's pictures, newest first, without the pictures themselves (those load one at a time).
    /// REM: System Media and Clip Art count only when the Sysop added them; My Media is only your own.
    static func media(_ library: MediaLibrary, sysop: String, myKey: String) async throws -> [MediaItem] {
        let query = CKQuery(recordType: "Media", predicate: NSPredicate(format: "library == %@", library.rawValue))
        let (results, _) = try await board.records(matching: query, desiredKeys: ["library", "title", "rule"],
                                                   resultsLimit: CKQueryOperation.maximumResults)
        let owner = library == .user ? myKey : sysop
        let down = await takenDown
        return results.compactMap { id, result -> MediaItem? in
            guard let record = try? result.get(), creator(of: record, myKey: myKey) == owner, !down.contains(id.recordName) else { return nil }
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
        return try await ContentFilter.screened(Data(contentsOf: url))   // REM: A-269: Apple's on-device picture check (ContentFilter.swift): a flagged picture isn't shown.
    }

    /// Adds a picture to a library. Pass it through BoardImages.prepared first.
    static func addMedia(_ library: MediaLibrary, title: String, data: Data) async throws -> MediaItem {
        try await ContentFilter.check(data)   // REM: A-269: Apple's on-device picture check (ContentFilter.swift): a flagged picture can't be posted.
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
        /// REM: his words, 2026-11-03: "i want posts to be multimedia if the imbed a youtube link or a picture from their
        /// camera". Step 1 of 3 (pictures; link previews and YouTube follow). The picture is a COPY kept in the post, so a
        /// profile-picture post still shows that picture after it changes again.
        var image: Data? = nil
        /// For an automatic profile-picture or banner post: that picture's record name ("avatar-<key>"), so taking the
        /// picture down hides it in the post too. Nil for an ordinary post.
        var pictureOf: String? = nil
    }

    /// One Post record → a Post, or nil if its author didn't really make it (anyone can create a record).
    private static func post(from record: CKRecord, myKey: String) -> Post? {
        guard let author = record["author"] as? String, creator(of: record, myKey: myKey) == author else { return nil }
        let image = (record["image"] as? CKAsset)?.fileURL.flatMap { try? Data(contentsOf: $0) }
        return Post(id: record.recordID.recordName, author: author,
                    handle: record["handle"] as? String ?? "",
                    text: record["text"] as? String ?? "",
                    posted: record.creationDate,
                    image: image,
                    pictureOf: record["pictureOf"] as? String)
    }

    /// A user's posts, newest first. A post counts only if its author really made it (anyone can create a record).
    static func posts(by author: String, myKey: String) async throws -> [Post] {
        let query = CKQuery(recordType: "Post", predicate: NSPredicate(format: "author == %@", author))
        let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        let found = results.compactMap { _, result -> Post? in
            guard let record = try? result.get() else { return nil }
            return post(from: record, myKey: myKey)
        }
        .sorted { ($0.posted ?? .distantPast) > ($1.posted ?? .distantPast) }
        return await ContentFilter.screened(found)   // REM: A-269: Apple's on-device picture check (ContentFilter.swift): a flagged picture isn't shown.
    }

    /// I post to my own feed, with a picture if I chose one (pass it through BoardImages.prepared first).
    static func post(_ text: String, image: Data? = nil, pictureOf: String? = nil, handle: String, myKey: String) async throws {
        if let image { try await ContentFilter.check(image) }   // REM: A-269: Apple's on-device picture check (ContentFilter.swift): a flagged picture can't be posted.
        let record = CKRecord(recordType: "Post", recordID: CKRecord.ID(recordName: "post-\(UUID().uuidString)"))
        record["author"] = myKey
        record["handle"] = handle
        record["text"] = text
        // REM: image and pictureOf are written only when there is one, so a text post still works on a board whose
        // Production schema doesn't have the new fields yet.
        var file: URL?
        if let image {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("post-\(UUID().uuidString).png")
            try image.write(to: url)
            file = url
            record["image"] = CKAsset(fileURL: url)
        }
        defer { if let file { try? FileManager.default.removeItem(at: file) } }
        if let pictureOf { record["pictureOf"] = pictureOf }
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
        let found = results.compactMap { _, result -> Post? in
            guard let record = try? result.get() else { return nil }
            return post(from: record, myKey: myKey)
        }
        .sorted { ($0.posted ?? .distantPast) > ($1.posted ?? .distantPast) }
        return await ContentFilter.screened(found)   // REM: A-269: Apple's on-device picture check (ContentFilter.swift): a flagged picture isn't shown.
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
        // REM: "BoardReport", not "Report": Rep Crew's Report is a different record (blueprint 0.2).
        let record = CKRecord(recordType: "BoardReport", recordID: CKRecord.ID(recordName: "report-\(UUID().uuidString)"))
        record["kind"] = "report"
        record["reported"] = reported.id
        record["reportedHandle"] = reported.handle
        record["fromHandle"] = from
        record["reason"] = reason
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    static func reports() async throws -> [Report] {
        let query = CKQuery(recordType: "BoardReport", predicate: NSPredicate(format: "kind == %@", "report"))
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
        // REM: 2026-11-11: never show iCloud's raw "Operation <id> was cancelled" to anyone.
        if error is CancellationError { return "The connection was interrupted. Tap Try Again." }
        guard let error = error as? CKError else { return error.localizedDescription }
        switch error.code {
        case .operationCancelled:
            return "The connection was interrupted. Tap Try Again."
        case .notAuthenticated:
            return "Sign in to iCloud in the Settings app, then try again."
        case .networkUnavailable, .networkFailure:
            return "No connection to iCloud. Check Wi-Fi or cellular, then try again."
        default:
            return error.localizedDescription
        }
    }
}

// MARK: - Callers' own pictures: a profile picture and a banner
//  REM: his feedback, build 56 (2026-11-02): "Why isn't there a banner image or an avatar profile picture here?"
//  (His 2026-10-30 word: "the picture and banner come later in the profile popup, never here" — the application.)
//  Stored as BoardImage records named "avatar-<key>" / "banner-<key>", so no new record type to deploy. Anyone could
//  create a record with that name, so a picture counts only when the caller it names made it.

enum CallerPictureKind: String, Identifiable, CaseIterable {
    var id: String { rawValue }
    case avatar, banner
    func recordName(_ key: String) -> String { "\(rawValue)-\(key)" }
}

extension Board {
    // MARK: Takedowns (Sysop Menu → Callers' Media)
    // REM: his feedback, build 56 (2026-11-02): "Is this where the sysop can see user's personal media like avatars and
    // banners or anything uploaded so the sysop can remove objectionable media?" CloudKit lets only a record's creator
    // delete it, so a moderator writes a Takedown record naming it, and every app hides what's taken down. A takedown
    // counts only if an officer or someone passing Moderate Callers' Media made it.

    /// Record names taken down, loaded at logon (Session.refreshAccess).
    @MainActor static var takenDown: Set<String> = []

    @MainActor static func loadTakedowns(info: SystemInfo, myKey: String) async {
        let query = CKQuery(recordType: "Takedown", predicate: NSPredicate(format: "kind == %@", "takedown"))
        guard let (results, _) = try? await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults) else { return }
        var found: [(target: String, by: String)] = []
        for (_, result) in results {
            guard let record = try? result.get(), let target = record["target"] as? String, let by = record["by"] as? String,
                  creator(of: record, myKey: myKey) == by else { continue }
            found.append((target, by))
        }
        let others = Array(Set(found.map(\.by)).filter { !info.isOfficer($0) })
        let access = (try? await Board.access(others, sysop: info.sysop, myKey: myKey)) ?? [:]
        let rule = info.table.access(.moderateMedia)
        takenDown = Set(found.filter { f in
            info.isOfficer(f.by) || access[f.by].map { rule.allows(level: $0.level, flags: Set($0.flags)) } == true
        }.map(\.target))
    }

    /// Take down (or restore) a caller's picture or upload, by its record name.
    @MainActor static func takeDown(_ target: String, _ on: Bool, myKey: String) async throws {
        let id = CKRecord.ID(recordName: "takedown-\(target)-\(myKey)")
        if on {
            let record = CKRecord(recordType: "Takedown", recordID: id)
            record["kind"] = "takedown"
            record["target"] = target
            record["by"] = myKey
            _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
            takenDown.insert(target)
        } else {
            do { _ = try await board.modifyRecords(saving: [], deleting: [id]) } catch let error as CKError where error.code == .unknownItem {}
            takenDown.remove(target)
        }
    }

    // MARK: Sysop Log (Renegade's SYSOP.LOG)
    // REM: his feedback, build 56 (2026-11-02): "Reports is probably reporting by users of objectional materials but it
    // could also show the sysop logs A sysop log used MCI codes and logged every aspect of the boards functions during a
    // users call. See renegade's documentation". Each caller's app writes one SysopLogLine per event, built from a
    // template whose %UN (handle) and %BN (board name) fill in, the way Renegade's MCI codes filled the log. Only the
    // Sysop's Reports screen reads them. Never fails the caller: a line that can't be written is skipped.

    struct LogLine: Identifiable, Equatable {
        let id: String
        let caller: String
        let line: String
        let posted: Date
    }

    /// Writes "%UN logged on" etc. for me. Fire and forget.
    @MainActor static func log(_ template: String, handle: String, myKey: String) {
        let line = template.replacingOccurrences(of: "%UN", with: handle).replacingOccurrences(of: "%BN", with: System.name)
        Task {
            let record = CKRecord(recordType: "SysopLogLine", recordID: CKRecord.ID(recordName: "log-\(UUID().uuidString)"))
            record["kind"] = "log"
            record["caller"] = myKey
            record["line"] = String(line.prefix(300))
            record["posted"] = Date()
            _ = try? await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        }
    }

    /// The log since a date, newest first. A line counts only if its caller wrote it.
    static func sysopLog(since: Date, myKey: String) async throws -> [LogLine] {
        let query = CKQuery(recordType: "SysopLogLine", predicate: NSPredicate(format: "kind == %@ AND posted > %@", "log", since as NSDate))
        let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        return results.compactMap { id, result -> LogLine? in
            guard let record = try? result.get(), let caller = record["caller"] as? String,
                  creator(of: record, myKey: myKey) == caller else { return nil }
            return LogLine(id: id.recordName, caller: caller, line: record["line"] as? String ?? "",
                           posted: record["posted"] as? Date ?? .distantPast)
        }
        .sorted { $0.posted > $1.posted }
    }

    // MARK: Events (Users Menu → Events), brought over from Rep Crew's Events.swift
    // REM: his word, 2026-11-02 (feedback on build 57: Events "not functional") → "bring events over". Rep Crew stored
    // events as CrewMessages; Legend has its own records: Event (kind, author, handle, details JSON, posted) and
    // EventRSVP ("rsvp-<event>-<caller>": event, member, handle, going). Each counts only if its writer made it.

    struct EventDetails: Codable, Equatable {
        var title = ""
        var startsAt = Date().addingTimeInterval(86_400)
        var endsAt = Date().addingTimeInterval(86_400 + 3_600)
        var location = ""
        var notes = ""
        /// A Get-Together: a place from Apple Maps, and Going / Not Going.
        var getTogether = false
        var latitude: Double? = nil
        var longitude: Double? = nil
        /// REM: 11-28 his "Bring everything from repcrew accountability over": Rep Crew's event poster ("they can also upload
        /// REM: their own from camera roll incase they have an event poster", 2026-10-25). The id of a Media record
        /// REM: (library "poster") holding a copy of the picture, so no new record type or field: Event and Media are
        /// REM: already in Production. Optional, so every event saved before keeps decoding.
        var poster: String? = nil
    }

    struct BoardEvent: Identifiable, Equatable {
        let id: String
        let author: String
        let handle: String
        var details: EventDetails
        var isPast: Bool { details.endsAt < Date() }
    }

    struct RSVP: Identifiable, Equatable {
        var id: String { member }
        let member: String
        let handle: String
        let going: Bool
    }

    static func events(myKey: String) async throws -> [BoardEvent] {
        let query = CKQuery(recordType: "Event", predicate: NSPredicate(format: "kind == %@", "event"))
        let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        let down = await takenDown
        return results.compactMap { id, result -> BoardEvent? in
            guard let record = try? result.get(), let author = record["author"] as? String, creator(of: record, myKey: myKey) == author,
                  !down.contains(id.recordName),
                  let details = (record["details"] as? String).flatMap({ try? JSONDecoder().decode(EventDetails.self, from: Data($0.utf8)) })
            else { return nil }
            return BoardEvent(id: id.recordName, author: author, handle: record["handle"] as? String ?? "", details: details)
        }
        .sorted { $0.details.startsAt < $1.details.startsAt }
    }

    /// Post a new event (id nil) or save over my own.
    static func saveEvent(id: String?, _ details: EventDetails, handle: String, myKey: String) async throws {
        let recordID = CKRecord.ID(recordName: id ?? "event-\(UUID().uuidString)")
        let record = (id == nil ? nil : try? await board.record(for: recordID)) ?? CKRecord(recordType: "Event", recordID: recordID)
        record["kind"] = "event"
        record["author"] = myKey
        record["handle"] = handle
        record["details"] = String(decoding: try JSONEncoder().encode(details), as: UTF8.self)
        record["posted"] = Date()
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    static func deleteEvent(_ id: String, poster: String? = nil) async throws {
        let ids = [id] + (poster.map { [$0] } ?? [])
        _ = try await board.modifyRecords(saving: [], deleting: ids.map { CKRecord.ID(recordName: $0) })
    }

    /// Saves an event poster: a Media record in library "poster" (never listed in a library; only its event shows it).
    /// Pass it through BoardImages.prepared first. Apple's on-device picture check runs first, as for every picture.
    static func addPoster(_ data: Data) async throws -> String {
        try await ContentFilter.check(data)
        let id = "media-\(UUID().uuidString)"
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(id).png")
        try data.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let record = CKRecord(recordType: "Media", recordID: CKRecord.ID(recordName: id))
        record["library"] = "poster"
        record["kind"] = "picture"
        record["title"] = ""
        record["picture"] = CKAsset(fileURL: file)
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        return id
    }

    static func rsvps(for event: String, myKey: String) async throws -> [RSVP] {
        let query = CKQuery(recordType: "EventRSVP", predicate: NSPredicate(format: "event == %@", event))
        let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        return results.compactMap { _, result -> RSVP? in
            guard let record = try? result.get(), let member = record["member"] as? String, creator(of: record, myKey: myKey) == member
            else { return nil }
            return RSVP(member: member, handle: record["handle"] as? String ?? "", going: (record["going"] as? Int ?? 0) == 1)
        }
        .sorted { $0.handle.localizedCaseInsensitiveCompare($1.handle) == .orderedAscending }
    }

    static func setRSVP(_ going: Bool, for event: String, handle: String, myKey: String) async throws {
        let id = CKRecord.ID(recordName: "rsvp-\(event)-\(myKey)")
        let record = (try? await board.record(for: id)) ?? CKRecord(recordType: "EventRSVP", recordID: id)
        record["event"] = event
        record["member"] = myKey
        record["handle"] = handle
        record["going"] = going ? 1 : 0
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    // MARK: Complaints (a caller reports content; moderators review and take it down)
    // REM: his words, 2026-11-02: "moderators should be allowed to take down objectional material by complaint of a user".
    // One Complaint record per report, on this board: what (target record name + a copy of the text), why, who.

    struct Complaint: Identifiable, Equatable {
        let id: String
        let target: String
        let what: String
        let excerpt: String
        let reason: String
        let by: String
        let made: Date?
    }

    static func complain(target: String, what: String, excerpt: String, reason: String, myKey: String) async throws {
        let record = CKRecord(recordType: "Complaint", recordID: CKRecord.ID(recordName: "complaint-\(UUID().uuidString)"))
        record["kind"] = "complaint"
        record["target"] = target
        record["what"] = what
        record["excerpt"] = String(excerpt.prefix(500))
        record["reason"] = String(reason.prefix(300))
        record["by"] = myKey
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    static func complaints(myKey: String) async throws -> [Complaint] {
        let query = CKQuery(recordType: "Complaint", predicate: NSPredicate(format: "kind == %@", "complaint"))
        let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        return results.compactMap { id, result -> Complaint? in
            guard let record = try? result.get(), let by = record["by"] as? String, creator(of: record, myKey: myKey) == by else { return nil }
            return Complaint(id: id.recordName, target: record["target"] as? String ?? "", what: record["what"] as? String ?? "",
                             excerpt: record["excerpt"] as? String ?? "", reason: record["reason"] as? String ?? "",
                             by: by, made: record.creationDate)
        }
        .sorted { ($0.made ?? .distantPast) > ($1.made ?? .distantPast) }
    }

    /// Every caller's own upload (My Media), with who uploaded it, for moderators.
    static func allCallerMedia(myKey: String) async throws -> [(item: MediaItem, owner: String)] {
        let query = CKQuery(recordType: "Media", predicate: NSPredicate(format: "library == %@", MediaLibrary.user.rawValue))
        let (results, _) = try await board.records(matching: query, desiredKeys: ["library", "title", "rule"],
                                                   resultsLimit: CKQueryOperation.maximumResults)
        return results.compactMap { id, result -> (item: MediaItem, owner: String)? in
            guard let record = try? result.get(), let owner = creator(of: record, myKey: myKey) else { return nil }
            return (MediaItem(id: id.recordName, library: .user, title: record["title"] as? String ?? "",
                              rule: record["rule"] as? String ?? "", added: record.creationDate), owner)
        }
        .sorted { ($0.item.added ?? .distantPast) > ($1.item.added ?? .distantPast) }
    }

    /// A caller's picture as stored, even if taken down (for the moderators' screen).
    static func callerPictureForReview(_ kind: CallerPictureKind, of key: String, myKey: String) async -> Data? {
        guard let record = try? await board.record(for: CKRecord.ID(recordName: kind.recordName(key))),
              creator(of: record, myKey: myKey) == key,
              let url = (record["image"] as? CKAsset)?.fileURL else { return nil }
        return try? Data(contentsOf: url)
    }

    static func callerPicture(_ kind: CallerPictureKind, of key: String, myKey: String) async -> Data? {
        if await takenDown.contains(kind.recordName(key)) { return nil }
        guard let record = try? await board.record(for: CKRecord.ID(recordName: kind.recordName(key))),
              creator(of: record, myKey: myKey) == key,
              let url = (record["image"] as? CKAsset)?.fileURL else { return nil }
        return await ContentFilter.screened(try? Data(contentsOf: url))   // REM: A-269: Apple's on-device picture check (ContentFilter.swift): a flagged picture isn't shown.
    }

    /// Do you have your own picture of this kind? Throws when iCloud can't say, so a caller never mistakes "couldn't
    /// look" for "none". REM: the Rep Crew copy (RepCrewCopy.swift) fills in a picture only where yours is empty.
    static func hasOwnCallerPicture(_ kind: CallerPictureKind, myKey: String) async throws -> Bool {
        do {
            let record = try await board.record(for: CKRecord.ID(recordName: kind.recordName(myKey)))
            return creator(of: record, myKey: myKey) == myKey
        } catch let error as CKError where error.code == .unknownItem {
            return false
        }
    }

    /// Your own picture. Pass it through BoardImages.prepared first; nil removes it.
    static func saveCallerPicture(_ kind: CallerPictureKind, _ data: Data?, myKey: String) async throws {
        let id = CKRecord.ID(recordName: kind.recordName(myKey))
        guard let data else {
            do { _ = try await board.modifyRecords(saving: [], deleting: [id]) }
            catch let error as CKError where error.code == .unknownItem {}
            return
        }
        try await ContentFilter.check(data)   // REM: A-269: Apple's on-device picture check (ContentFilter.swift): a flagged picture can't be posted.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(kind.rawValue)-\(UUID().uuidString).png")
        try data.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let record = (try? await board.record(for: id)) ?? CKRecord(recordType: "BoardImage", recordID: id)
        record["image"] = CKAsset(fileURL: file)
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    // MARK: The Sysop's profile picture for someone (amber 258)
    // REM: amber 258, from Rep Crew (e16e9d5), his word 2026-10-25: "as head coach i want to be able to maintain the user
    // REM: lists i want to overide their avitar or add one if one is missing". In Legend the head coach is the Sysop (his
    // REM: 11-08 "legend bbs is the tie breaker"). CloudKit lets only a record's creator change it, so the Sysop's picture is
    // REM: a BoardImage of the Sysop's own named "sysop-avatar-<their key>" — an existing record type, no iCloud schema
    // REM: change (his 21:3x). It counts only when the Sysop made it, and it wins over their own picture everywhere, theirs
    // REM: too. Remove it and their own picture shows again.

    static func sysopAvatarRecordName(_ key: String) -> String { "sysop-avatar-\(key)" }

    /// The Sysop's picture for this caller, or nil when the Sysop hasn't set one (or it was taken down).
    static func sysopAvatar(of key: String, sysop: String, myKey: String) async -> Data? {
        let name = sysopAvatarRecordName(key)
        if await takenDown.contains(name) { return nil }
        guard let record = try? await board.record(for: CKRecord.ID(recordName: name)),
              creator(of: record, myKey: myKey) == sysop,
              let url = (record["image"] as? CKAsset)?.fileURL else { return nil }
        return await ContentFilter.screened(try? Data(contentsOf: url))   // REM: A-269: Apple's on-device picture check (ContentFilter.swift): a flagged picture isn't shown.
    }

    /// Sysop only: set this caller's picture (pass it through BoardImages.prepared first), or nil to take yours off.
    static func saveSysopAvatar(_ data: Data?, for key: String) async throws {
        let id = CKRecord.ID(recordName: sysopAvatarRecordName(key))
        guard let data else {
            do { _ = try await board.modifyRecords(saving: [], deleting: [id]) }
            catch let error as CKError where error.code == .unknownItem {}
            return
        }
        try await ContentFilter.check(data)   // REM: A-269: Apple's on-device picture check (ContentFilter.swift): a flagged picture can't be posted.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("sysop-avatar-\(UUID().uuidString).png")
        try data.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let record = (try? await board.record(for: id)) ?? CKRecord(recordType: "BoardImage", recordID: id)
        record["image"] = CKAsset(fileURL: file)
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }
}

// MARK: - Member messages (amber 100), sealed so only the two people can read them

/// REM: amber 100, his word 2026-11-08: "these arnt supposed to be real emails, real emails are done via apple mail these
/// REM: are quick one or two line messages probably less than 255 characters but i dont want to limit them".
/// REM: The public database is readable by any iCloud user (MailEngine plan, step 2), so each message is sealed with a key
/// REM: only the sender and receiver can make (MessageLock.swift); the record holds the sealed bytes, never the words.
/// REM: Record type "MemberNote" and Caller.messageKey are new: in production they need the one Deploy to Production click.
extension Board {
    struct SealedNote: Identifiable, Equatable {
        let id: String
        let fromKey: String
        let toKey: String
        let sealed: Data
        let sent: Date?
    }

    /// Publish my message key's public half on my caller record (only that field is written).
    static func saveMessageKey(_ publicKey: Data, myKey: String) async throws {
        let record = CKRecord(recordType: "Caller", recordID: callerID(myKey))
        record["messageKey"] = publicKey
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    /// Someone's published message key, or nil if they haven't opened Messages yet.
    static func messageKey(of key: String) async throws -> Data? {
        do {
            return try await board.record(for: callerID(key))["messageKey"] as? Data
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    static func sendNote(_ sealed: Data, to: String, myKey: String) async throws {
        let record = CKRecord(recordType: "MemberNote")
        record["toKey"] = to
        record["fromKey"] = myKey
        record["sealed"] = sealed
        _ = try await board.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    /// REM: amber 275 (Rep Crew 130d486, direct messages to a member's Inbox): iCloud tells this device when a message
    /// REM: names me. The words are sealed, so the alert can't show them (Legend wins: messages stay sealed); it opens to
    /// REM: Legend, and Reply on it seals the answer on this device (CrewReplies). Uses the existing MemberNote type.
    static func setMessageAlerts(_ on: Bool, myKey: String) async {
        #if !os(tvOS)
        let id = "legend-notes-\(myKey)"
        guard on else {
            _ = try? await board.modifySubscriptions(saving: [], deleting: [id])
            return
        }
        let subscription = CKQuerySubscription(recordType: "MemberNote", predicate: NSPredicate(format: "toKey == %@", myKey),
                                               subscriptionID: id, options: [.firesOnRecordCreation])
        let info = CKSubscription.NotificationInfo()
        info.title = "Rep Crew Accountability"
        info.alertBody = "You have a new message."
        info.soundName = "default"
        info.category = MessageCenter.category
        // Who to answer when Reply is used on the notification.
        info.desiredKeys = ["fromKey"]
        subscription.notificationInfo = info
        _ = try? await board.modifySubscriptions(saving: [subscription], deleting: [])
        #endif
    }

    /// Notes to me and from me, newest first. The sender is checked against who really wrote the record.
    static func notes(myKey: String) async throws -> [SealedNote] {
        var all: [SealedNote] = []
        for field in ["toKey", "fromKey"] {
            let query = CKQuery(recordType: "MemberNote", predicate: NSPredicate(format: "%K == %@", field, myKey))
            let (results, _) = try await board.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
            for (id, result) in results {
                guard let record = try? result.get(), let sealed = record["sealed"] as? Data,
                      let to = record["toKey"] as? String, let from = creator(of: record, myKey: myKey),
                      from == record["fromKey"] as? String else { continue }
                all.append(SealedNote(id: id.recordName, fromKey: from, toKey: to, sealed: sealed, sent: record.creationDate))
            }
        }
        var seen = Set<String>()
        return all.filter { seen.insert($0.id).inserted }.sorted { ($0.sent ?? .distantPast) > ($1.sent ?? .distantPast) }
    }
}
