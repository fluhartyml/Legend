//
//  SysopMenu.swift
//  Legend
//
//  Renegade's * commands: the sysop's editors. Each command lives here and nowhere else.
//  REM: his word, 2026-10-30: "the survey menu needs either an acs or flag privelage to access". Every row that someone
//  besides the Sysop could use sits behind its ACS (Security Levels); a row you can't use isn't shown.

import SwiftUI

struct SysopMenu: View {
    // REM: its rows (order, names, icons, rules, on/off) are the Menu Editor's; Legend's starting rows are in MenuSystem.swift.
    var body: some View {
        ConfiguredMenu(menu: .sysop)
    }
}
