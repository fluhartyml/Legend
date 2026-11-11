//
//  System.swift
//  Legend
//
//  REM: his word, 2026-10-30: "for debugging we should use the code name 'System' where we refer to this app
//  software or BBS software". The System Name is the board's own name (Renegade's system configuration),
//  never a group's or a crew's.
//  REM: his word, 2026-10-31: "we are going touse legend as my bbs name". The Sysop sets it in Sysop Menu →
//  System Info (Renegade's %BN). It lives on the System record; this phone keeps the last one it saw, so the
//  Shuttle shows it before anyone signs in.

import Combine
import Foundation

enum System {
    // REM: his word, 2026-10-30: "yes please because it was tribal to refer to legend bulletin board system as
    // often as you could because the tribes system was the uniting factor". The name is said on every screen.
    @MainActor static var name: String { SystemName.shared.name }

    /// The name a brand-new board starts with, until its Sysop sets one.
    /// REM: 2026-11-11 his word: "the legend app only shows on the shuttle login menu. that needs to be temporarily disabled".
    /// The Rep Crew client starts as Rep Crew Accountability; Legend's name comes back when Client.isRepCrew is off.
    static var starterName: String { Client.isRepCrew ? "Rep Crew Accountability" : "Legend APP" }
    /// The Shuttle's line under the picture, until the Sysop writes their own.
    /// REM: "connect" and "users", never "call" or "callers" — his word 2026-10-31: "callers" was "a tad bit deceitful."
    static var starterShuttleText: String {
        Client.isRepCrew ? "Sign in to get started. New crew members fill out a short application next."
                         : "Sign in to connect to the system. New crew members fill out a short application next."
    }
}

/// The board's name, watched by every screen so a change shows everywhere at once.
@MainActor
final class SystemName: ObservableObject {
    static let shared = SystemName()

    @Published private(set) var name: String
    @Published private(set) var shuttleText: String
    /// The board's tagline or motto (System Info). Empty = none.
    @Published private(set) var tagline: String
    /// The Shuttle picture fills the Shuttle's background (System Info). Kept on the device, because the Shuttle shows
    /// before anyone signs in and can read the board.
    @Published private(set) var shuttleBackground: Bool
    // REM  THE SYSOP'S NAME, FOR WHERE A SCREEN MEANS THE PERSON — his word 2026-11-06 (amber 111.2): "Sysop" as a position
    // REM  stays; the name fills in where the screen means the person (Renegade's %SN). Kept on the device, because
    // REM  Contact the Sysop opens from the Shuttle before anyone signs in. Empty = none set in System Info.
    @Published private(set) var sysopName: String

    private init() {
        name = UserDefaults.standard.string(forKey: "systemName") ?? System.starterName
        shuttleText = UserDefaults.standard.string(forKey: "shuttleText") ?? System.starterShuttleText
        tagline = UserDefaults.standard.string(forKey: "tagline") ?? ""
        shuttleBackground = UserDefaults.standard.object(forKey: "shuttleBackground") as? Bool ?? true
        sysopName = UserDefaults.standard.string(forKey: "sysopName") ?? ""
    }

    func setSysopName(_ new: String) {
        let value = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value != sysopName else { return }
        sysopName = value
        UserDefaults.standard.set(value, forKey: "sysopName")
    }

    func setShuttleBackground(_ on: Bool) {
        guard on != shuttleBackground else { return }
        shuttleBackground = on
        UserDefaults.standard.set(on, forKey: "shuttleBackground")
    }

    func setTagline(_ new: String) {
        let value = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value != tagline else { return }
        tagline = value
        UserDefaults.standard.set(value, forKey: "tagline")
    }

    func setShuttleText(_ new: String) {
        let trimmed = new.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = trimmed.isEmpty ? System.starterShuttleText : trimmed
        guard value != shuttleText else { return }
        shuttleText = value
        UserDefaults.standard.set(value, forKey: "shuttleText")
    }

    func set(_ new: String) {
        let trimmed = new.trimmingCharacters(in: .whitespaces)
        let value = trimmed.isEmpty ? System.starterName : trimmed
        guard value != name else { return }
        name = value
        UserDefaults.standard.set(value, forKey: "systemName")
    }
}
