//
//  SysopMenu.swift
//  Legend
//
//  Renegade's * commands: the sysop's editors. Each command lives here and nowhere else.
//  REM: his word, 2026-10-30: "the survey menu needs either an acs or flag privelage to access". Every row that someone
//  besides the Sysop could use sits behind its ACS (Security Levels); a row you can't use isn't shown.

import SwiftUI

struct SysopMenu: View {
    @EnvironmentObject private var session: Session

    var body: some View {
        MenuFrame(page: "Sysop Menu") {
            Section {
                if session.can(.userEditor) {
                    NavigationLink { UserEditor() } label: {
                        MenuRow(title: "User Editor", icon: "person.3.fill", renegade: "*U")
                    }
                }
                if session.can(.validation) {
                    NavigationLink { ValidationScreen() } label: {
                        MenuRow(title: "Validation", icon: "person.crop.circle.badge.plus", renegade: "*S")
                    }
                }
                if session.can(.sysopMail) {
                    NavigationLink { SysopMailScreen() } label: {
                        MenuRow(title: "Sysop Mail", icon: "envelope.open.fill")
                    }
                }
                if session.can(.systemInfo) {
                    NavigationLink { SystemInfoScreen() } label: {
                        MenuRow(title: "System Info", icon: "character.cursor.ibeam", renegade: "*P")
                    }
                }
                if session.can(.reports) {
                    NavigationLink { ReportsScreen() } label: {
                        MenuRow(title: "Reports", icon: "exclamationmark.bubble.fill")
                    }
                }
                if session.can(.logonSequence) {
                    NavigationLink { LogonSequenceEditor() } label: {
                        MenuRow(title: "Logon Sequence", icon: "door.left.hand.open")
                    }
                }
                if session.can(.securityLevels) {
                    NavigationLink { SecurityLevels() } label: {
                        MenuRow(title: "Security Levels", icon: "list.number", renegade: "*P")
                    }
                }
                if session.can(.coSysops) {
                    NavigationLink { UserEditor(coSysopsOnly: true) } label: {
                        MenuRow(title: "Co-Sysops", icon: "person.2.badge.gearshape.fill")
                    }
                }
            }
            if session.isSysop {
                Section {
                    PlannedRow(title: "Conference Editor", icon: "rectangle.3.group.fill", renegade: "*R")
                    PlannedRow(title: "Message Base Editor", icon: "bubble.left.fill", renegade: "*B")
                    PlannedRow(title: "View Home As", icon: "eye.fill")
                }
            }
        }
    }
}
