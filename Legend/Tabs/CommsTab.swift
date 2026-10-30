//
//  CommsTab.swift
//  Legend
//
//  Comms: private mail (Renegade's MM and ME). REM: his finding, 2026-10-30: a message must open in a mail reader
//  (from, date, the whole letter, Reply / Delete / Next), never jump to the sender's profile.

import SwiftUI

struct CommsTab: View {
    var body: some View {
        MenuFrame(page: "Comms") {
            Section {
                PlannedRow(title: "Read E-mail", icon: "tray.full.fill", renegade: "MM")
                PlannedRow(title: "Send E-mail", icon: "square.and.pencil", renegade: "ME")
            }
        }
    }
}
