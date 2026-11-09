//
//  UserNumbers.swift
//  Legend
//
//  Everyone's user number, BBS style: the Sysop is 01, then everyone in the order their application reached the board.
//
//  REM: amber 250 (checklist #40, Rep Crew 6af6dfc + d664ca0), settled 2026-11-08: Rep Crew's features merge into Legend,
//  REM: "legend bbs is the tie breaker". His Rep Crew words, 2026-10-25, seeing "Crew member 2" on his own card: "i should
//  REM: have been number one" · "make my number 01". Two digits, "01" … "99", then "100".
//  REM: Read from the Caller records' creationDate (Caller.applied), which a later save doesn't change, so a number never
//  REM: moves when someone edits their profile. Nothing new is stored. On a BBS, deleting an account lost its number;
//  REM: Legend keeps the account, so it keeps the number.
//

import Foundation

extension Board {
    /// "01", "02" … "99", then "100".
    static func numberText(_ number: Int) -> String { String(format: "%02d", number) }

    /// Every caller's number: the Sysop 1, then everyone else by when their application reached the board.
    static func userNumbers(_ callers: [Caller], sysop: String?) -> [String: Int] {
        var numbers: [String: Int] = [:]
        if let sysop { numbers[sysop] = 1 }
        let others = callers.filter { $0.id != sysop }.sorted { ($0.applied ?? .distantFuture) < ($1.applied ?? .distantFuture) }
        for (index, caller) in others.enumerated() { numbers[caller.id] = index + (sysop == nil ? 1 : 2) }
        return numbers
    }

    /// One caller's number, read fresh from the board; nil when the board didn't answer.
    static func userNumber(of key: String, sysop: String?) async -> Int? {
        guard let callers = try? await allCallers() else { return nil }
        return userNumbers(callers, sysop: sysop)[key]
    }
}
