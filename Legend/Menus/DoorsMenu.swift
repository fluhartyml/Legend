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
                PlannedRow(title: "Leaderboards", icon: "chart.bar.fill")
            }
        }
    }
}
