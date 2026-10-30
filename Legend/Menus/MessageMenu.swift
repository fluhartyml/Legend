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
                PlannedRow(title: "Inbox", icon: "tray.full.fill", renegade: "MM")
                PlannedRow(title: "Send Mail", icon: "square.and.pencil", renegade: "ME")
                PlannedRow(title: "Lobby", icon: "bubble.left.and.bubble.right.fill", renegade: "MA")
                PlannedRow(title: "Challenge Boards", icon: "bubble.left.fill", renegade: "MA")
                PlannedRow(title: "Must-Read Announcements", icon: "exclamationmark.bubble.fill", renegade: "OS")
                PlannedRow(title: "Message the Head Coach", icon: "envelope.fill", renegade: "OC")
            }
        }
    }
}
