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
                if session.isSysop {
                    NavigationLink { ValidationScreen() } label: {
                        MenuRow(title: "Validation", icon: "person.crop.circle.badge.plus", renegade: "*S")
                    }
                }
                if session.can(.surveyMenu) {
                    // REM: Renegade's NEWUSER.INF, the questionnaire after the application. Renegade had no menu command
                    // for it (the sysop edited the file), so no Renegade letter shows.
                    NavigationLink { SurveyScreen() } label: {
                        MenuRow(title: "Survey Menu", icon: "list.bullet.clipboard.fill")
                    }
                }
                if session.isSysop {
                    NavigationLink { SysopMailScreen() } label: {
                        MenuRow(title: "Sysop Mail", icon: "envelope.open.fill")
                    }
                    NavigationLink { SecurityLevels() } label: {
                        MenuRow(title: "Security Levels", icon: "list.number", renegade: "*P")
                    }
                    NavigationLink { UserEditor(coSysopsOnly: true) } label: {
                        MenuRow(title: "Co-Sysops", icon: "person.2.badge.gearshape.fill")
                    }
                }
            }
            if session.isSysop {
                Section {
                    PlannedRow(title: "Conference Editor", icon: "rectangle.3.group.fill", renegade: "*R")
                    PlannedRow(title: "Message Base Editor", icon: "bubble.left.fill", renegade: "*B")
                    PlannedRow(title: "System Name", icon: "character.cursor.ibeam", renegade: "*P")
                    PlannedRow(title: "View Home As", icon: "eye.fill")
                }
            }
        }
    }
}
