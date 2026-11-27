//
//  LegendTypes.swift
//  Legend (app + widget)
//
//  REM: Michael 2026-11-27: "its supposed to be read only for crew rep ... you are wiring everyting into
//  rep crews icloud container above where smitty can see today so your guys edits dont effect smittys
//  app useage today." Then he evaluates Legend, warns Smitty, and redeploys this code to Rep Crew's app ID.
//
//  REM: So every record type Legend shares with Rep Crew gets a Legend-only name while we test.
//  Rep Crew never queries these names, so nothing Legend writes can show up on Smitty's phones,
//  and Legend never saves over one of Smitty's records. Rep Crew stays frozen and untouched.
//
//  REM: At the changeover back to Rep Crew's app ID, set `legendOnly` to false: the same code then uses
//  Rep Crew's real type names. Do not flip it before he says the changeover is happening.
//

import CloudKit

enum LegendTypes {
    /// True while Legend is being tested inside Rep Crew's container. False only at the changeover.
    static let legendOnly = true

    private static func named(_ repCrewName: String) -> CKRecord.RecordType {
        legendOnly ? "Legend" + repCrewName : repCrewName
    }

    static let coachGrant = named("CoachGrant")
    static let crewBan = named("CrewBan")
    static let crewChallenge = named("CrewChallenge")
    static let crewMessage = named("CrewMessage")
    /// Blueprint 7.2: a challenge's photo strip (PhotoBoard.swift) and a leader's removal of one.
    static let crewPhoto = named("CrewPhoto")
    static let photoRemoval = named("PhotoRemoval")
    static let joinRequest = named("JoinRequest")
    static let libraryHidden = named("LibraryHidden")
    static let membership = named("Membership")
    static let messageRemoval = named("MessageRemoval")
    static let progress = named("Progress")
    static let startOver = named("StartOver")
    static let startOverDone = named("StartOverDone")
    /// Blueprint 1.4: Legend's own record from the start (Rep Crew has no such type), so it keeps its name at the changeover.
    static let groupSettings: CKRecord.RecordType = "GroupSettings"
    /// Blueprint 2.2: a group's workout for one date. Legend's own record, keeps its name at the changeover.
    static let dayPlan: CKRecord.RecordType = "DayPlan"
}

/// Rep Crew's real type names, for READING Smitty's records (blueprint 1.1: "Read Rep Crew's groups, read-only").
/// REM: Michael 2026-11-27: "its supposed to be read only for crew rep". Never build a CKRecord or a save with these:
/// REM: a write always goes through LegendTypes above. Queries only.
enum RepCrewReadOnly {
    static let crewMessage: CKRecord.RecordType = "CrewMessage"
    static let crewChallenge: CKRecord.RecordType = "CrewChallenge"
    static let crewPhoto: CKRecord.RecordType = "CrewPhoto"
    static let membership: CKRecord.RecordType = "Membership"
    static let messageRemoval: CKRecord.RecordType = "MessageRemoval"
    static let coachGrant: CKRecord.RecordType = "CoachGrant"
}
