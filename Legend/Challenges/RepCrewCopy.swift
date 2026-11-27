//
//  RepCrewCopy.swift
//  Legend
//
//  Once your email is verified, Legend copies in what your iCloud account has in the Rep Crew app — your challenges,
//  their exercises, every rep you logged and your Health pairings, plus your Rep Crew name and picture where Legend's
//  are empty — so Legend opens looking like your Rep Crew. Once per person, and only after a full, successful read.
//
//  REM: his yes, 2026-11-13 19:3x: "for smitty's repcrew accountability it would be nice if it made him sign up as a new
//  REM: user but after he verified his email and was able to log it it was like he just logged onto rep crew
//  REM: accountability same with his daughter so i can show them what we have been working on and after they give me
//  REM: the go ahead then we move it all to rep crew accountability" → "yes build the smitty copy step what about me? do
//  REM: i see what i had on rep crew accountability app too?" It is for everyone, him included.
//  REM: READ ONLY on Rep Crew. Rep Crew stays exactly as it is until they give the go-ahead, so nothing here writes,
//  REM: changes or deletes anything in Rep Crew's private database or its Profile records. Only fetches.
//  REM: WHERE IT READS: Rep Crew keeps challenges with SwiftData in the person's PRIVATE database of
//  REM: iCloud.com.accountability.dailyrepcrew (Rep Crew RepCrewApp.swift). Core Data's mirroring writes each object as a
//  REM: CD_<Entity> record with CD_<field> values in the zone "com.apple.coredata.cloudkit.zone"; Bools are 0/1 numbers
//  REM: and a to-one relationship is a STRING holding the other record's name (CD_ExerciseGoal.CD_challenge,
//  REM: CD_RepEntry.CD_goal, CD_HealthMatch.CD_goal — the same shapes as Legend's CloudKit-Schema.ckdb). The whole zone is
//  REM: read with a zone-changes fetch, which needs no query indexes, so there is nothing to deploy for it.
//  REM: NO DUPLICATES: a challenge already in Legend (same crewID, or for a solo one the same title and creation time) is
//  REM: not added again. Its exercises (matched by name) get only Rep Crew's reps from days Legend has none for that
//  REM: exercise, so a day logged in both apps never counts twice. Rep Crew's CrewMember list isn't copied: Legend's
//  REM: schema has no CD_CrewMember type in use, and adding one needs his deploy.
//  REM: Not on Apple TV: email verification (EmailVerification.swift) isn't there either.
//

#if !os(tvOS)
import CloudKit
import Foundation
import SwiftData

enum RepCrewCopy {
    /// Rep Crew's own SwiftData zone in your private iCloud.
    private static let zone = CKRecordZone.ID(zoneName: "com.apple.coredata.cloudkit.zone", ownerName: CKCurrentUserDefaultName)
    private static var database: CKDatabase { CKContainer(identifier: SharedChallenges.containerID).privateCloudDatabase }

    /// True once the challenge store and Rep Crew are the same container (blueprint 0.5): there is nothing to copy.
    static var sameZone: Bool { ChallengeStore.containerID == SharedChallenges.containerID }

    /// Per person (their Rep Crew ID), like EmailVerification.verifiedOnKey.
    static func doneKey(_ crewKey: String) -> String { "repCrewCopiedOn.\(crewKey)" }

    /// What a finished copy brought in.
    struct Result {
        var challenges = 0
        var reps = 0
        var broughtSomething: Bool { challenges > 0 || reps > 0 }
    }

    /// Already done for this person, on this device or (through iCloud key-value storage) on another of theirs.
    static func isDone(_ crewKey: String) -> Bool {
        UserDefaults.standard.object(forKey: doneKey(crewKey)) != nil
            || NSUbiquitousKeyValueStore.default.object(forKey: doneKey(crewKey)) != nil
    }

    private static func markDone(_ crewKey: String) {
        UserDefaults.standard.set(Date.now, forKey: doneKey(crewKey))
        NSUbiquitousKeyValueStore.default.set(Date.now, forKey: doneKey(crewKey))
        NSUbiquitousKeyValueStore.default.synchronize()
    }

    /// Runs the copy if it hasn't been done for this person. Nil when nothing happened or it must try again later (no
    /// iCloud, a network failure); then it isn't marked done, so the next refresh tries again.
    @MainActor static func runIfDue(session: Session) async -> Result? {
        guard session.emailVerified, let crewKey = await SharedChallenges.crewKey(), !isDone(crewKey) else { return nil }
        NSUbiquitousKeyValueStore.default.synchronize()
        guard !isDone(crewKey) else { return nil }
        // REM: merge blueprint 0.6 (B-003), 2026-11-27: since 0.5 the challenge store IS Rep Crew's own private zone, so
        // REM: copying that zone into itself would only repeat every challenge. The person now opens their Rep Crew data
        // REM: directly ("it was like he just logged onto rep crew accountability", his 2026-11-13). The name and picture
        // REM: fill still runs: Legend's board profile and Rep Crew's Profile are different records.
        if sameZone {
            guard await copyProfile(crewKey: crewKey, session: session) else { return nil }
            markDone(crewKey)
            return Result()
        }
        guard let records = await fetchAll() else { return nil }
        // The name and picture first: they only fill what's empty, so a retry after a failed save changes nothing twice.
        guard await copyProfile(crewKey: crewKey, session: session) else { return nil }
        guard let context = ChallengeStore.container?.mainContext else { return nil }
        let result: Result
        do {
            result = try merge(records, into: context)
        } catch {
            context.rollback()
            return nil
        }
        markDone(crewKey)
        return result
    }

    // MARK: Reading Rep Crew (fetch only)

    /// Every record in Rep Crew's SwiftData zone. Empty when the person never used Rep Crew; nil on any failure.
    private static func fetchAll() async -> [CKRecord]? {
        var records: [CKRecord] = []
        var token: CKServerChangeToken?
        while true {
            do {
                let changes = try await database.recordZoneChanges(inZoneWith: zone, since: token)
                for (_, result) in changes.modificationResultsByID {
                    guard case .success(let modification) = result else { return nil }
                    records.append(modification.record)
                }
                token = changes.changeToken
                if !changes.moreComing { return records }
            } catch let error as CKError where noZone(error) {
                return []   // Never used Rep Crew with this iCloud account: nothing to copy.
            } catch {
                return nil
            }
        }
    }

    private static func noZone(_ error: CKError) -> Bool {
        let missing: Set<CKError.Code> = [.zoneNotFound, .userDeletedZone]
        if missing.contains(error.code) { return true }
        guard error.code == .partialFailure, let parts = error.partialErrorsByItemID?.values, !parts.isEmpty else { return false }
        return parts.allSatisfy { ($0 as? CKError).map { missing.contains($0.code) } ?? false }
    }

    private static func text(_ record: CKRecord, _ field: String) -> String {
        if let value = record["CD_\(field)"] as? String { return value }
        // Core Data moves a long value into a file beside the record.
        if let url = (record["CD_\(field)_ckAsset"] as? CKAsset)?.fileURL, let value = try? String(contentsOf: url, encoding: .utf8) {
            return value
        }
        return ""
    }
    private static func number(_ record: CKRecord, _ field: String) -> Int { (record["CD_\(field)"] as? NSNumber)?.intValue ?? 0 }
    private static func flag(_ record: CKRecord, _ field: String) -> Bool { number(record, field) != 0 }
    private static func date(_ record: CKRecord, _ field: String) -> Date? { record["CD_\(field)"] as? Date }

    // MARK: Into Legend's store

    private static func same(_ a: String, _ b: String) -> Bool {
        a.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(b.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
    }

    @MainActor private static func merge(_ records: [CKRecord], into context: ModelContext) throws -> Result {
        let byType = Dictionary(grouping: records, by: \.recordType)
        let goalsOf = Dictionary(grouping: byType["CD_ExerciseGoal"] ?? []) { text($0, "challenge") }
        let entriesOf = Dictionary(grouping: byType["CD_RepEntry"] ?? []) { text($0, "goal") }
        let matchesOf = Dictionary(grouping: byType["CD_HealthMatch"] ?? []) { text($0, "goal") }
        // Rep Crew's own copy of a challenge before one it rebuilt from the crew's board, so the real one is the one added.
        let challenges = (byType["CD_Challenge"] ?? []).sorted { !flag($0, "restoredFromCrew") && flag($1, "restoredFromCrew") }

        var here = try context.fetch(FetchDescriptor<Challenge>())
        var result = Result()
        for record in challenges {
            let crewID = text(record, "crewID")
            let title = text(record, "title")
            let createdAt = date(record, "createdAt") ?? .distantPast
            let match = here.first { challenge in
                crewID.isEmpty
                    ? challenge.crewID.isEmpty && challenge.title == title && abs(challenge.createdAt.timeIntervalSince(createdAt)) < 1
                    : challenge.crewID == crewID
            }
            let goals = (goalsOf[record.recordID.recordName] ?? []).sorted { number($0, "order") < number($1, "order") }

            if let match {
                // Already here: only the reps and pairings it's missing, on exercises it already has.
                for goalRecord in goals {
                    guard let goal = match.allGoals.first(where: { same($0.name, text(goalRecord, "name")) }) else { continue }
                    let cal = Calendar.current
                    let loggedDays = Set(goal.allEntries.map { cal.startOfDay(for: $0.loggedAt) })
                    for entryRecord in entriesOf[goalRecord.recordID.recordName] ?? [] {
                        guard let at = date(entryRecord, "loggedAt"), !loggedDays.contains(cal.startOfDay(for: at)) else { continue }
                        add(entryRecord, loggedAt: at, to: goal, context: context)
                        result.reps += 1
                    }
                    let paired = Set(goal.allHealthMatches.map(\.workoutKey))
                    for matchRecord in matchesOf[goalRecord.recordID.recordName] ?? [] where !paired.contains(text(matchRecord, "workoutKey")) {
                        add(matchRecord, to: goal, context: context)
                    }
                }
                continue
            }

            let challenge = Challenge(title: title, startDate: date(record, "startDate") ?? createdAt, days: number(record, "days"))
            challenge.createdAt = createdAt
            challenge.crewID = crewID
            challenge.leaderID = text(record, "leaderID")
            challenge.isPublic = flag(record, "isPublic")
            challenge.restoredFromCrew = flag(record, "restoredFromCrew")
            challenge.restoredDay = number(record, "restoredDay")
            challenge.restoredRepsToday = number(record, "restoredRepsToday")
            challenge.weekdays = text(record, "weekdays")
            context.insert(challenge)
            for goalRecord in goals {
                let goal = ExerciseGoal(name: text(goalRecord, "name"), dailyTarget: number(goalRecord, "dailyTarget"),
                                        order: number(goalRecord, "order"))
                goal.unitName = text(goalRecord, "unitName")
                goal.challenge = challenge
                context.insert(goal)
                for entryRecord in entriesOf[goalRecord.recordID.recordName] ?? [] {
                    guard let at = date(entryRecord, "loggedAt") else { continue }
                    add(entryRecord, loggedAt: at, to: goal, context: context)
                    result.reps += 1
                }
                for matchRecord in matchesOf[goalRecord.recordID.recordName] ?? [] {
                    add(matchRecord, to: goal, context: context)
                }
            }
            here.append(challenge)
            result.challenges += 1
        }
        if context.hasChanges { try context.save() }
        return result
    }

    @MainActor private static func add(_ record: CKRecord, loggedAt: Date, to goal: ExerciseGoal, context: ModelContext) {
        let entry = RepEntry(count: number(record, "count"), loggedAt: loggedAt)
        entry.startedAt = date(record, "startedAt")
        entry.note = text(record, "note")
        entry.goal = goal
        context.insert(entry)
    }

    @MainActor private static func add(_ record: CKRecord, to goal: ExerciseGoal, context: ModelContext) {
        let match = HealthMatch(workoutKey: text(record, "workoutKey"), workoutName: text(record, "workoutName"),
                                sourceName: text(record, "sourceName"))
        match.countRaw = text(record, "countRaw").isEmpty ? HealthCount.off.rawValue : text(record, "countRaw")
        match.createdAt = date(record, "createdAt") ?? .now
        match.goal = goal
        context.insert(match)
    }

    // MARK: Name and picture

    /// Your Rep Crew name and picture (its public `profile.<your ID>`, read only) onto your Legend crew member record,
    /// only where Legend's is empty. False when it must try again later.
    @MainActor private static func copyProfile(crewKey: String, session: Session) async -> Bool {
        guard let me = session.me, let myKey = session.myKey else { return false }
        let record: CKRecord
        do {
            record = try await SharedChallenges.space.record(for: CKRecord.ID(recordName: "profile.\(crewKey)"))
        } catch let error as CKError where error.code == .unknownItem {
            return true   // No Rep Crew profile: nothing to bring.
        } catch {
            return false
        }
        // Anyone can make a record with any name; it's yours only when CloudKit says you wrote it (Rep Crew's own rule).
        guard SharedChallenges.creator(of: record, crewKey: crewKey) == crewKey else { return true }

        let name = (record["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let handle = me.handle.trimmingCharacters(in: .whitespacesAndNewlines)
        let realName = me.realName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty, handle.isEmpty || realName.isEmpty {
            do {
                try await session.rename(handle: handle.isEmpty ? name : me.handle, realName: realName.isEmpty ? name : me.realName)
            } catch {
                return false
            }
        }

        guard let url = (record["photo"] as? CKAsset)?.fileURL, let raw = try? Data(contentsOf: url),
              let picture = BoardImages.prepared(raw) else { return true }
        do {
            guard try await !Board.hasOwnCallerPicture(.avatar, myKey: myKey) else { return true }
            // REM: A-269: Apple's on-device picture check (ContentFilter.swift); a flagged picture isn't brought over.
            guard await !ContentFilter.isSensitive(picture) else { return true }
            try await Board.saveCallerPicture(.avatar, picture, myKey: myKey)
            CallerPictures.shared.set(.avatar, picture, for: myKey)
            return true
        } catch {
            return false
        }
    }
}
#endif
