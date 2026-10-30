//
//  DoorsMenu.swift
//  Legend
//
//  Renegade's D commands. In Legend the doors are the challenges.

import SwiftUI

struct DoorsMenu: View {
    var body: some View {
        MenuFrame(page: "Doors Menu") {
            Section {
                PlannedRow(title: "Your Challenges", icon: "flag.checkered", renegade: "DD")
                PlannedRow(title: "New Challenge", icon: "plus.circle.fill")
                PlannedRow(title: "My Week", icon: "calendar")
                // REM: his word, 2026-10-30: "add quests to legend app", after showing Duolingo's Quests page (likely the
                // "Quests" in Hannah's tab list, 10-29). Daily quests are small goals finished in one sitting; they count
                // toward a monthly quest that pays a badge you keep. Inspiration, not a copy.
                PlannedRow(title: "Quests", icon: "rosette")
            }
        }
    }
}
