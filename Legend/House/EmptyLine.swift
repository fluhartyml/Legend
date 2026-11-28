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
//  REM: ⛔ 2026-11-28 10:3x HIS WORD: "yes fix 1 through 5 in one build" (HIG survey item 1: "why arnt we using standard apple
//  REM: human interface design language?") — the hand-built icon + line is now Apple's ContentUnavailableView (HIG: empty
//  REM: states), same call sites. Apple's own fonts, so it scales with the text-size setting; the old font: argument is gone.
//

import SwiftUI

struct EmptyLine: View {
    let text: String
    let icon: String

    init(_ text: String, icon: String) {
        self.text = text; self.icon = icon
    }

    var body: some View {
        ContentUnavailableView {
            Image(systemName: icon).accessibilityHidden(true)
        } description: {
            Text(text)
        }
    }
}
