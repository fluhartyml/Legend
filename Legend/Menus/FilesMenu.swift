//
//  FilesMenu.swift
//  Legend
//
//  Renegade's F commands: the file areas.

import SwiftUI

struct FilesMenu: View {
    // REM: its rows (order, names, icons, rules, on/off) are the Menu Editor's; Legend's starting rows are in MenuSystem.swift.
    var body: some View {
        ConfiguredMenu(menu: .files)
    }
}
