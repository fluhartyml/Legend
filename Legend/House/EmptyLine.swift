//
//  EmptyLine.swift
//  Legend
//
//  A friendly empty state: an icon plus one line saying what will show up there.
//
//  REM: amber 008 / 008.1, his word 2026-11-06: "all three apps" — "an icon plus one line, like 'Titles you open show up
//  REM: here'" (FilmNoir IMG_0798, ActivityTracker IMG_0780). Legend already had the one line on every screen that can be
//  REM: empty; this adds the icon, in one place so every screen matches. The icon is decoration (VoiceOver reads the line).
//  REM: "Where a permission is the cause, add why and the Access button": no Legend screen is empty because of a
//  REM: permission (photos and camera are asked when you tap them; Health and notifications fill no list), so none has one.
//

import SwiftUI

struct EmptyLine: View {
    let text: String
    let icon: String
    var font: Font = AppFont.body

    init(_ text: String, icon: String, font: Font = AppFont.body) {
        self.text = text; self.icon = icon; self.font = font
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon).font(font).foregroundStyle(.tint).accessibilityHidden(true)
            Text(text).font(font).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
