//
//  UsersMenu.swift
//  Legend
//
//  Renegade's O commands about people: the user list, today's callers, your stats, conferences.

import SwiftUI

struct UsersMenu: View {
    // REM: its rows (order, names, icons, rules, on/off) are the Menu Editor's; Legend's starting rows are in MenuSystem.swift.
    var body: some View {
        // REM: GV-113: who's exercising now sits at the top, one live row per person (ExercisingNow.swift).
        ConfiguredMenu(menu: .users) { ExercisingNowRows() }
    }
}
