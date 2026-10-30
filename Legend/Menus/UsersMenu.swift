//
//  UsersMenu.swift
//  Legend
//
//  Renegade's O commands about people: the user list, today's callers, your stats, conferences.

import SwiftUI

struct UsersMenu: View {
    var body: some View {
        MenuFrame(page: "Users Menu") {
            Section {
                PlannedRow(title: "Crew Directory", icon: "person.text.rectangle.fill", renegade: "OU")
                PlannedRow(title: "Who Logged Today", icon: "clock.fill", renegade: "OL")
                PlannedRow(title: "Your Profile and Score", icon: "person.crop.circle.fill", renegade: "OB")
                PlannedRow(title: "Groups", icon: "person.3.sequence.fill", renegade: "OR")
                PlannedRow(title: "Events", icon: "pin.fill")
            }
        }
    }
}
