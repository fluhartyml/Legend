//
//  VerifiedSeal.swift
//  Legend
//
//  An olive checkmark seal after the name of someone the Sysop validated, and the board's officers.
//
//  REM: amber 256 (checklist #46, Rep Crew 9fd54ad), settled 2026-11-08: Rep Crew's features merge into Legend, "legend
//  REM: bbs is the tie breaker". Rep Crew puts it after members at level 11 and up, which in Rep Crew means a coach approved
//  REM: them. Claude's call: in Legend, level 11 is only "application sent" (Earned.validated), so every caller would wear
//  REM: it. The same meaning in Legend is Sysop-validated (a Member) or an officer, so that's who gets it. Olive drab and
//  REM: not blue, as in Rep Crew, so it doesn't read as the platform's blue check. Read from the Validation records the
//  REM: Sysop already writes; nothing new is stored.
//

import SwiftUI

struct VerifiedSeal: View {
    static let olive = Color(red: 0.42, green: 0.48, blue: 0.20)
    let on: Bool

    var body: some View {
        if on {
            Image(systemName: "checkmark.seal.fill")
                .font(AppFont.bodyBold)
                .foregroundStyle(Self.olive)
                .accessibilityLabel("Verified")
        }
    }
}

extension Session {
    /// Who wears the verified seal among these callers: Sysop-validated, or an officer.
    func verified(_ keys: [String]) async -> Set<String> {
        guard let system, let myKey else { return [] }
        let validated = (try? await Board.validated(keys, sysop: system.sysop, myKey: myKey)) ?? []
        return validated.union(keys.filter { system.isOfficer($0) })
    }
}
