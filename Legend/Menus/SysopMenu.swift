//
//  SysopMenu.swift
//  Legend
//
//  Renegade's * commands: the sysop's editors. Each command lives here and nowhere else.

import SwiftUI

struct SysopMenu: View {
    var body: some View {
        MenuFrame(page: "Sysop Menu") {
            Section {
                PlannedRow(title: "User Editor", icon: "person.3.fill", renegade: "*U")
                NavigationLink { ValidationScreen() } label: {
                    MenuRow(title: "Validation", icon: "person.crop.circle.badge.plus", renegade: "*S")
                }
                // REM: Renegade's NEWUSER.INF, the questionnaire after the application. Its own row: Renegade had no menu
                // command for it (the sysop edited the file), so no Renegade letter shows.
                NavigationLink { SurveyScreen() } label: {
                    MenuRow(title: "New User Survey", icon: "list.bullet.clipboard.fill")
                }
                PlannedRow(title: "Conference Editor", icon: "rectangle.3.group.fill", renegade: "*R")
                PlannedRow(title: "Message Base Editor", icon: "bubble.left.fill", renegade: "*B")
                PlannedRow(title: "System Name", icon: "character.cursor.ibeam", renegade: "*P")
                PlannedRow(title: "Security Levels", icon: "list.number", renegade: "*P")
                PlannedRow(title: "Co-Sysops", icon: "person.2.badge.gearshape.fill")
                PlannedRow(title: "View Home As", icon: "eye.fill")
            }
        }
    }
}
