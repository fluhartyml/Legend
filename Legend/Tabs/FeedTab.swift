//
//  FeedTab.swift
//  Legend
//
//  The main message base (Renegade's MA), what Rep Crew called the Lobby.

import SwiftUI

struct FeedTab: View {
    var body: some View {
        MenuFrame(page: "Feed") {
            Section {
                PlannedRow(title: "Main Message Base", icon: "bubble.left.and.bubble.right.fill", renegade: "MA")
            }
        }
    }
}
