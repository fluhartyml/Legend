//
//  FilesMenu.swift
//  Legend
//
//  Renegade's F commands: the file areas.

import SwiftUI

struct FilesMenu: View {
    var body: some View {
        MenuFrame(page: "Files Menu") {
            Section {
                PlannedRow(title: "Library", icon: "books.vertical.fill", renegade: "FL")
                PlannedRow(title: "Crew Media", icon: "photo.on.rectangle", renegade: "FL")
            }
        }
    }
}
