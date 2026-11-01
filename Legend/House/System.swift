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
    static let starterName = "Legend APP"
}

/// The board's name, watched by every screen so a change shows everywhere at once.
@MainActor
final class SystemName: ObservableObject {
    static let shared = SystemName()

    @Published private(set) var name: String

    private init() {
        name = UserDefaults.standard.string(forKey: "systemName") ?? System.starterName
    }

    func set(_ new: String) {
        let trimmed = new.trimmingCharacters(in: .whitespaces)
        let value = trimmed.isEmpty ? System.starterName : trimmed
        guard value != name else { return }
        name = value
        UserDefaults.standard.set(value, forKey: "systemName")
    }
}
