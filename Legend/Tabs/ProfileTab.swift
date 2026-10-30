//
//  ProfileTab.swift
//  Legend
//
//  You (Renegade's OB, your stats), plus the settings and sign-out that belong to you.
//  REM: his word, 2026-10-30: a profile is "a design language" shared by users, events, challenges and groups.
//  Tap a picture to enlarge; long-press, if you own it, to Add / Replace / Remove / Reposition.

import SwiftUI

struct ProfileTab: View {
    var body: some View {
        MenuFrame(page: "Profile") {
            Section {
                PlannedRow(title: "Your Profile and Score", icon: "person.crop.circle.fill", renegade: "OB")
            }
            Section {
                PlannedRow(title: "Settings", icon: "gearshape")
                PlannedRow(title: "About", icon: "info.circle")
                PlannedRow(title: "Sign Out", icon: "rectangle.portrait.and.arrow.right", renegade: "HC")
            }
        }
    }
}
