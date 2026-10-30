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
                PlannedRow(title: "Message Bases", icon: "bubble.left.fill", renegade: "MA")
                PlannedRow(title: "Bulletins", icon: "exclamationmark.bubble.fill", renegade: "OS")
                PlannedRow(title: "Feedback to Sysop", icon: "envelope.fill", renegade: "OC")
            }
        }
    }
}
