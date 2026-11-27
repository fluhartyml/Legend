//
//  ChallengeSeal.swift
//  Legend
//
//  One finished-challenge seal beside a name on a board, with how many challenges they finished: bronze 1–4, silver
//  5–9, gold 10 and up.
//
//  REM: amber 231 (checklist #21, Rep Crew f3767b8 + e08e8a5). His words, 2026-10-24: "a gold checkmark seal for every
//  REM: challenge completed. should there be a color code to them" · "yeah silver bronze gold sounds olympic like". One
//  REM: seal plus a number, not one per challenge (a row of twenty won't fit under a name), and not blue so it doesn't read
//  REM: as a "verified" check — Claude's suggestions, his "yeah". "×7" = one seal times seven, his word: "yes switch it to
//  REM: x7" (a superscript would drop below the 18 pt floor).
//  REM: Rep Crew showed it in its Crew Directory. Legend's members are Legend board keys, which Rep Crew's container
//  REM: doesn't know, so in Legend it sits on the challenge boards, where everyone is a Rep Crew member ID.
//  REM: Counted from Progress records in Rep Crew's iCloud container (only records the person wrote), against each
//  REM: challenge's length — Rep Crew's count, so both apps show the same number. Nothing new is stored.
//

import CloudKit
import SwiftUI

struct ChallengeSeal: View {
    let count: Int

    /// Bronze 1–4, silver 5–9, gold 10 and up.
    static func color(_ count: Int) -> Color {
        switch count {
        case 10...: Color(red: 0.85, green: 0.68, blue: 0.21)
        case 5...: Color(red: 0.75, green: 0.76, blue: 0.79)
        default: Color(red: 0.80, green: 0.50, blue: 0.24)
        }
    }

    var body: some View {
        if count > 0 {
            Label("×\(count)", systemImage: "checkmark.seal.fill")
                .font(AppFont.bodyBold)
                .foregroundStyle(Self.color(count))
                .accessibilityLabel(count == 1 ? "1 challenge finished" : "\(count) challenges finished")
        }
    }
}

extension SharedChallenges {
    /// How many challenges someone finished: every day of the challenge marked complete in their own Progress records,
    /// checked against the challenge's length.
    static func finishedChallenges(_ memberID: String, crewKey: String) async -> Int {
        let query = CKQuery(recordType: LegendTypes.progress, predicate: NSPredicate(format: "memberID == %@ AND complete == 1", memberID))
        guard let (results, _) = try? await space.records(matching: query, resultsLimit: 400) else { return 0 }
        var days: [String: Set<Int>] = [:]
        for record in results.compactMap({ try? $0.1.get() }) where creator(of: record, crewKey: crewKey) == memberID {
            guard let crewID = record["crewID"] as? String, let day = record["dayNumber"] as? Int else { continue }
            days[crewID, default: []].insert(day)
        }
        guard !days.isEmpty,
              let found = try? await space.records(for: days.keys.map { CKRecord.ID(recordName: $0) }) else { return 0 }
        return found.filter { recordID, result in
            guard let length = (try? result.get())?["days"] as? Int, length > 0 else { return false }
            return (days[recordID.recordName]?.count ?? 0) >= length
        }.count
    }
}
