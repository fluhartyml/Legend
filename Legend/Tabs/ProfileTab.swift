//
//  ProfileTab.swift
//  Legend
//
//  You (Renegade's OB, your stats), plus the settings and sign-out that belong to you.
//  REM: his word, 2026-10-30: a profile is "a design language" shared by users, events, challenges and groups.
//  Tap a picture to enlarge; long-press, if you own it, to Add / Replace / Remove / Reposition.

import SwiftUI

struct ProfileTab: View {
    @EnvironmentObject private var session: Session
    @State private var email: String?

    var body: some View {
        MenuFrame(page: "Profile") {
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.me?.handle ?? "").font(AppFont.heading)
                    Text(session.me?.realName ?? "").font(AppFont.body).foregroundStyle(.secondary)
                    if let email {
                        // REM: only you see this; it lives in your private iCloud database.
                        Text(email).font(AppFont.body).foregroundStyle(.secondary)
                    }
                    if let flags = session.me?.flags, !flags.isEmpty {
                        Text("Flags \(flags.joined(separator: " "))").font(AppFont.body).monospaced()
                    }
                    Text("Level \(session.level) · \(session.table.name(for: session.level))\(session.title.isEmpty ? "" : " · " + session.title)")
                        .font(AppFont.body)
                    Text(session.isSysop ? "Sysop" : session.isValidated ? "Validated user" : "Waiting for the Sysop to validate you")
                        .font(AppFont.body)
                }
                .padding(.vertical, 4)
            }
            Section {
                PlannedRow(title: "Your Stats", icon: "person.crop.circle.fill", renegade: "OB")
                // REM: his word, 2026-11-01: conferences by ZIP code, read once, never tracked.
                NavigationLink { ZipCodeScreen() } label: {
                    HStack {
                        MenuRow(title: "ZIP Code", icon: "mappin.circle.fill")
                        if let zip = session.me?.zip { Text(zip).font(AppFont.body).foregroundStyle(.secondary).monospacedDigit() }
                    }
                }
            }
            Section {
                PlannedRow(title: "Settings", icon: "gearshape")
                PlannedRow(title: "About", icon: "info.circle")
                Button { session.logoff() } label: {
                    MenuRow(title: "Logoff", icon: "rectangle.portrait.and.arrow.right", renegade: "HC")
                }
            }
        }
        .task { email = await Board.myEmail() }
    }
}
