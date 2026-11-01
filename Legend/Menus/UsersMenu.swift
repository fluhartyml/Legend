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
                NavigationLink { UserList() } label: {
                    MenuRow(title: "User List", icon: "person.text.rectangle.fill", renegade: "OU")
                }
                PlannedRow(title: "Last Users", icon: "clock.fill", renegade: "OL")
                PlannedRow(title: "Conferences", icon: "person.3.sequence.fill", renegade: "OR")
                PlannedRow(title: "Events", icon: "pin.fill")
            }
        }
    }
}
