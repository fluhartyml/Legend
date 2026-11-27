//
//  ChallengeRestore.swift
//  Legend
//
//  Brings back challenges this device lost (the app deleted before its store reached your own iCloud) from the shared
//  copy: every challenge you lead (CrewChallenge.leaderID) and every one you joined (Membership.memberID), with your days
//  from your Progress records.
//
//  REM: amber 217 (checklist #7, Rep Crew 942e74e). Settled 2026-11-08: Rep Crew's features merge into Legend. His Rep Crew
//  REM: word 2026-10-24: "icloud is the bridge between piers so if a pier deleted their app it doesnt effect the rest of
//  REM: the crew". Legend's challenges already live in your private iCloud (amber 211); this is the second bridge.
//  REM: Progress keeps one total per day, not one per exercise. A day is rebuilt only where the split is certain: a
//  REM: one-exercise challenge, or a finished day whose total equals the targets. Any other day is left empty rather than
//  REM: guessed (house rule: never invent data), and a rebuilt challenge never posts a lower total over today's board.
//  REM: When your own iCloud copy of the same challenge arrives, it is the real one and the rebuilt copy is removed.
//  REM: Rep Crew's iCloud container (his word 2026-11-08 21:1x/21:2x).
//

import CloudKit
import Foundation
import SwiftData

extension SharedChallenges {
    /// Every challenge you lead or joined, as the shared space has it. Finished ones included.
    static func myChallenges(crewKey: String) async -> [SharedChallenge] {
        var found: [String: SharedChallenge] = [:]
        let led = CKQuery(recordType: LegendTypes.crewChallenge, predicate: NSPredicate(format: "leaderID == %@", crewKey))
        if let (results, _) = try? await space.records(matching: led, resultsLimit: 200) {
            for record in results.compactMap({ try? $0.1.get() }) {
                if let shared = shared(from: record, crewKey: crewKey) { found[shared.id] = shared }
            }
        }
        let joined = CKQuery(recordType: LegendTypes.membership, predicate: NSPredicate(format: "memberID == %@", crewKey))
        if let (results, _) = try? await space.records(matching: joined, resultsLimit: 200) {
            let ids = results.compactMap { try? $0.1.get() }
                .filter { creator(of: $0, crewKey: crewKey) == crewKey }
                .compactMap { $0["crewID"] as? String }.filter { found[$0] == nil }
                .filter { !$0.hasPrefix("group.") }   // Blueprint 5.7: a group membership isn't a challenge
            if !ids.isEmpty, let records = try? await space.records(for: ids.map { CKRecord.ID(recordName: $0) }) {
                for (_, result) in records {
                    if let record = try? result.get(), let shared = shared(from: record, crewKey: crewKey) { found[shared.id] = shared }
                }
            }
        }
        return Array(found.values)
    }

    /// Your days on one challenge: day number → (total, every goal met).
    static func myDays(crewID: String, crewKey: String) async -> [Int: (reps: Int, complete: Bool)] {
        let query = CKQuery(recordType: LegendTypes.progress, predicate: NSPredicate(format: "crewID == %@ AND memberID == %@", crewID, crewKey))
        guard let (results, _) = try? await space.records(matching: query, resultsLimit: 400) else { return [:] }
        var days: [Int: (reps: Int, complete: Bool)] = [:]
        for record in results.compactMap({ try? $0.1.get() }) {
            guard let day = record["dayNumber"] as? Int, creator(of: record, crewKey: crewKey) == crewKey else { continue }
            days[day] = (record["reps"] as? Int ?? 0, (record["complete"] as? Int ?? 0) == 1)
        }
        return days
    }

    /// You leave a challenge you joined: your Membership goes, so it isn't rebuilt and the board drops you.
    static func leave(crewID: String, crewKey: String) async {
        guard !crewID.isEmpty else { return }
        _ = try? await space.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: "\(crewID).\(crewKey)")])
    }

    /// Rebuilds any challenge of yours that's in the shared space but not on this device.
    @MainActor static func restore(context: ModelContext, crewKey: String) async {
        removeRebuiltDuplicates(context: context)
        let here = Set(((try? context.fetch(FetchDescriptor<Challenge>())) ?? []).map(\.crewID).filter { !$0.isEmpty })
        for shared in await myChallenges(crewKey: crewKey) where !here.contains(shared.id) {
            let challenge = Challenge(title: shared.title, startDate: shared.startDate, days: shared.days)
            challenge.crewID = shared.id
            challenge.leaderID = shared.leaderID
            challenge.isPublic = shared.isPublic
            challenge.restoredFromCrew = true
            context.insert(challenge)
            var goals: [ExerciseGoal] = []
            for (order, goal) in shared.goals.enumerated() {
                let exercise = ExerciseGoal(name: goal.name, dailyTarget: goal.target, order: order)
                exercise.unitName = ExerciseUnit(stored: goal.unit).rawValue
                exercise.challenge = challenge
                context.insert(exercise)
                goals.append(exercise)
            }
            let days = await myDays(crewID: shared.id, crewKey: crewKey)
            for (number, day) in days where day.reps > 0 {
                guard let date = Calendar.current.date(byAdding: .day, value: number - 1, to: challenge.startDate),
                      let at = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: date) else { continue }
                for (goal, count) in split(reps: day.reps, complete: day.complete, across: goals) where count > 0 {
                    let entry = RepEntry(count: count, loggedAt: at)
                    entry.goal = goal
                    context.insert(entry)
                }
            }
            if let today = challenge.dayNumber(), let day = days[today] {
                challenge.restoredDay = today
                challenge.restoredRepsToday = day.reps
            }
        }
        try? context.save()
    }

    /// Each exercise's share of a day's total, only where it is certain. Otherwise none.
    static func split(reps: Int, complete: Bool, across goals: [ExerciseGoal]) -> [(ExerciseGoal, Int)] {
        if goals.count == 1, let goal = goals.first { return [(goal, reps)] }
        let targets = goals.reduce(0) { $0 + $1.dailyTarget }
        if complete && reps == targets { return goals.map { ($0, $0.dailyTarget) } }
        return []
    }

    /// Your own iCloud copy of a challenge wins over one rebuilt from the shared copy.
    @MainActor static func removeRebuiltDuplicates(context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<Challenge>())) ?? []
        var removed = false
        for (_, copies) in Dictionary(grouping: all.filter { !$0.crewID.isEmpty }, by: \.crewID) where copies.count > 1 {
            let originals = copies.filter { !$0.restoredFromCrew }
            let keep = originals.isEmpty ? Array(copies.prefix(1)) : originals
            for copy in copies where !keep.contains(where: { $0 === copy }) {
                context.delete(copy)
                removed = true
            }
        }
        if removed { try? context.save() }
    }
}
