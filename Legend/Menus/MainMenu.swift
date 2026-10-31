//
//  MainMenu.swift
//  Legend
//
//  The Home tab: the menus that aren't a tab of their own. It only jumps to them (Renegade's -^ "go to menu").
//  Inbox, Lobby, Leaderboards and your profile live in their tabs now, so they're not repeated here.
//  REM: his TestFlight note, 2026-10-30 07:14: "map out a bbs structure so commands arnt listed in multiple
//  areas. Commands are menu commands." · his word: "model the app around the Renegade menu system".

import SwiftUI

struct MainMenu: View {
    @EnvironmentObject private var session: Session

    var body: some View {
        MenuFrame(page: "Home") {
            if !session.isValidated {
                Section {
                    Text("Your application is with the Sysop. Pull down to check again.").font(AppFont.body)
                }
            }
            Section {
                if session.can(.messageMenu) {
                    NavigationLink { MessageMenu() } label: { MenuRow(title: "Message Menu", icon: "envelope.fill", renegade: "M") }
                }
                if session.can(.doorsMenu) {
                    NavigationLink { DoorsMenu() } label: { MenuRow(title: "Doors Menu", icon: "flag.checkered", renegade: "D") }
                }
                if session.can(.filesMenu) {
                    NavigationLink { FilesMenu() } label: { MenuRow(title: "Files Menu", icon: "books.vertical.fill", renegade: "F") }
                }
                if session.can(.usersMenu) {
                    NavigationLink { UsersMenu() } label: { MenuRow(title: "Users Menu", icon: "person.3.fill", renegade: "O") }
                }
            }
            Section {
                // REM: the sysop's menu is its own branch (Renegade's * commands), behind its ACS (Security Levels):
                // Co-Sysops and the Sysop to start.
                if session.can(.sysopMenu) {
                    NavigationLink { SysopMenu() } label: { MenuRow(title: "Sysop Menu", icon: "key.fill", renegade: "*") }
                }
            } footer: {
                Text("Build \(BuildStamp.number) · \(BuildStamp.commit)").font(AppFont.body)
            }
        }
        .refreshable { try? await session.refreshAccess() }
    }
}
