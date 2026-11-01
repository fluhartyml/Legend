//
//  DoorsMenu.swift
//  Legend
//
//  Renegade's D commands: the doors.
//  REM: his word, 2026-10-30: "challenges are part of rep acountabilities vernacular not legend apps". Legend says doors.

import SwiftUI

struct DoorsMenu: View {
    // REM: its rows (order, names, icons, rules, on/off) are the Menu Editor's; Legend's starting rows are in MenuSystem.swift.
    var body: some View {
        ConfiguredMenu(menu: .doors)
    }
}
