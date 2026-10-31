//
//  MessageMenu.swift
//  Legend
//
//  Renegade's M commands: mail, message bases, bulletins, paging the sysop.

import SwiftUI

struct MessageMenu: View {
    @EnvironmentObject private var session: Session

    var body: some View {
        MenuFrame(page: "Message Menu") {
            Section {
                PlannedRow(title: "Message Bases", icon: "bubble.left.fill", renegade: "MA")
                PlannedRow(title: "Bulletins", icon: "exclamationmark.bubble.fill", renegade: "OS")
                PlannedRow(title: "Feedback to Sysop", icon: "envelope.fill", renegade: "OC")
                // REM: his word, 2026-10-30: "i would have it off the messages menu". Here only, behind its own ACS
                // (Security Levels → Survey Menu); it left the Sysop Menu (one command, one place).
                if session.can(.surveyMenu) {
                    NavigationLink { SurveyScreen() } label: {
                        MenuRow(title: "Survey Menu", icon: "list.bullet.clipboard.fill")
                    }
                }
            }
        }
    }
}
