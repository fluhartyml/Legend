//
//  MainMenu.swift
//  Legend
//
//  The Main Menu: Renegade's start menu. It only jumps to the other menus (Renegade's -^ "go to menu").
//  REM: his TestFlight note, 2026-10-30 07:14: "map out a bbs structure so commands arnt listed in multiple
//  areas. Commands are menu commands." · his word: "model the app around the Renegade menu system".

import SwiftUI

struct MainMenu: View {
    var body: some View {
        NavigationStack {
            MenuFrame(page: "Main Menu") {
                Section {
                    NavigationLink { MessageMenu() } label: { MenuRow(title: "Message Menu", icon: "envelope.fill", renegade: "M") }
                    NavigationLink { DoorsMenu() } label: { MenuRow(title: "Doors Menu", icon: "flag.checkered", renegade: "D") }
                    NavigationLink { FilesMenu() } label: { MenuRow(title: "Files Menu", icon: "books.vertical.fill", renegade: "F") }
                    NavigationLink { UsersMenu() } label: { MenuRow(title: "Users Menu", icon: "person.3.fill", renegade: "O") }
                }
                Section {
                    PlannedRow(title: "Settings", icon: "gearshape")
                    PlannedRow(title: "About", icon: "info.circle")
                    PlannedRow(title: "Sign Out", icon: "rectangle.portrait.and.arrow.right", renegade: "HC")
                }
                Section {
                    // REM: the sysop's menu is its own branch (Renegade's * commands). Who may open it comes with
                    // access levels; for now everyone on this R&D build can.
                    NavigationLink { SysopMenu() } label: { MenuRow(title: "Sysop Menu", icon: "key.fill", renegade: "*") }
                } footer: {
                    Text("Build \(BuildStamp.number) · \(BuildStamp.commit)").font(AppFont.body)
                }
            }
        }
    }
}
