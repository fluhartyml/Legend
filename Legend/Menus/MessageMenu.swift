//
//  MessageMenu.swift
//  Legend
//
//  Renegade's M commands: mail, message bases, bulletins, paging the sysop.

import SwiftUI

struct MessageMenu: View {
    // REM: its rows (order, names, icons, rules, on/off) are the Menu Editor's; Legend's starting rows are in MenuSystem.swift.
    var body: some View {
        ConfiguredMenu(menu: .message)
    }
}
