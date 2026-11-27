//
//  EarnedSteps.swift
//  Legend
//
//  The two automatic levels above Member, read from what each person did (checklist #52, blueprint 7.2):
//    16  joined someone's challenge (a Membership they wrote — a group membership doesn't count)
//    55  started their own challenge (a CrewChallenge they lead), the last automatic step
//
//  REM: his yes 2026-11-27 17:3x: "yes build all seven in legend". Rep Crew's rule (Access.swift, Rep Crew 1ce3a64), his
//  REM: words 2026-10-24: "i want the lower access levels to be automatic where the upper moderator above is more manual
//  REM: moderator is probably the last automatic level because a moderator starts their own challenge" · "yes build it".
//  REM: Only records the person wrote count (CloudKit's creator, not the record's own words), so forging one is the same
//  REM: as doing the thing and buys nothing. Coach (250) and Head Coach (255) stay by hand, as in Rep Crew.
//  REM: Smitty's Rep Crew records count too, READ ONLY (RepCrewReadOnly, his 2026-11-27 "its supposed to be read only for
//  REM: crew rep"), so a crew member who already joined or started in Rep Crew keeps that step in Legend.
//  REM: Queries use fields already QUERYABLE in Production (memberID, leaderID), so no index deploy.
//

import CloudKit
import Foundation

enum EarnedSteps {
    struct Done: Equatable {
        var joined: Set<String> = []
        var led: Set<String> = []
    }

    private static var space: CKDatabase { SharedChallenges.space }

    /// Who among `keys` joined someone's challenge, and who started one. `myKey` maps CloudKit's "current user" name.
    static func load(_ keys: [String], myKey: String) async -> Done {
        var done = Done()
        guard !keys.isEmpty else { return done }
        // CloudKit's IN takes a list; keep each one modest.
        for chunk in stride(from: 0, to: keys.count, by: 100).map({ Array(keys[$0..<min($0 + 100, keys.count)]) }) {
            for type in [LegendTypes.crewChallenge, RepCrewReadOnly.crewChallenge] {
                for record in await records(type, NSPredicate(format: "leaderID IN %@", chunk)) {
                    guard let id = record["leaderID"] as? String,
                          SharedChallenges.creator(of: record, crewKey: myKey) == id else { continue }
                    done.led.insert(id)
                }
            }
            for type in [LegendTypes.membership, RepCrewReadOnly.membership] {
                for record in await records(type, NSPredicate(format: "memberID IN %@", chunk)) {
                    guard let id = record["memberID"] as? String,
                          SharedChallenges.creator(of: record, crewKey: myKey) == id,
                          let crewID = record["crewID"] as? String, !crewID.hasPrefix("group."),
                          (record["leaderID"] as? String) != id else { continue }
                    done.joined.insert(id)
                }
            }
        }
        return done
    }

    private static func records(_ type: CKRecord.RecordType, _ predicate: NSPredicate) async -> [CKRecord] {
        var out: [CKRecord] = []
        guard var (results, cursor) = try? await space.records(matching: CKQuery(recordType: type, predicate: predicate), resultsLimit: 200) else { return [] }
        while true {
            out += results.compactMap { try? $0.1.get() }
            guard let next = cursor, let page = try? await space.records(continuingMatchFrom: next, resultsLimit: 200) else { break }
            (results, cursor) = page
        }
        return out
    }
}
