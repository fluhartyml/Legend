//
//  MessageMenu.swift
//  Legend
//
//  Renegade's M commands: mail, message bases, bulletins, paging the sysop.

import SwiftUI

struct MessageMenu: View {
    var body: some View {
        MenuFrame(page: "Message Menu") {
            Section {
                PlannedRow(title: "Challenge Boards", icon: "bubble.left.fill", renegade: "MA")
                PlannedRow(title: "Must-Read Announcements", icon: "exclamationmark.bubble.fill", renegade: "OS")
                PlannedRow(title: "Message the Head Coach", icon: "envelope.fill", renegade: "OC")
            }
        }
    }
}
