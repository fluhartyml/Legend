//
//  LegendApp.swift
//  Legend
//
//  Legend is the sandbox where Rep Crew is rebuilt from scratch on the Renegade BBS menu model.
//  REM: his words, 2026-10-30: "lets put this current version on the back burner and start from scratch" ·
//  "a swift file for every screen in the app meaning every menu and every profile".
//  The plan is Workshop/Rep-Crew-Menu-Tree-DRAFT-2026-10-30.html in the apartment.

import SwiftUI

@main
struct LegendApp: App {
    var body: some Scene {
        WindowGroup {
            // REM: the logon sequence (Shuttle, Application, Welcome) comes first in the tree but is designed
            // next; until then the app opens straight on the Main Menu.
            MainMenu()
        }
    }
}
