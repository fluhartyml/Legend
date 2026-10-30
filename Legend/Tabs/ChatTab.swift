//
//  ChatTab.swift
//  Legend
//
//  Private mail (Renegade's MM and ME). REM: his finding, 2026-10-30: a message must open in a mail reader
//  (from, date, the whole letter, Reply / Delete / Next), never jump to the sender's profile.

import SwiftUI

struct ChatTab: View {
    var body: some View {
        MenuFrame(page: "Chat") {
            Section {
                PlannedRow(title: "Inbox", icon: "tray.full.fill", renegade: "MM")
                PlannedRow(title: "Send Mail", icon: "square.and.pencil", renegade: "ME")
            }
        }
    }
}
