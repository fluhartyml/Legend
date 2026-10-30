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
                PlannedRow(title: "File Areas", icon: "books.vertical.fill", renegade: "FL")
                PlannedRow(title: "Uploads", icon: "photo.on.rectangle", renegade: "FL")
            }
        }
    }
}
