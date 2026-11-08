//
//  AppFont.swift
//  Legend
//
//  REM: his house rule: 18 pt is the floor for every piece of text. Use these, never .body or .caption.
//  REM: amber line 202, his "yes" 2026-11-08 14:23: Legend's words START at 18 pt (his readable size, so he never
//  REM: needs the slider) and still follow the text-size setting for anyone who uses it — how Rep Crew works (its
//  REM: build 224) and what Apple expects. Rule: feedback_18pt_minimum_font, "the user's text-size setting wins".
//  ⚠️ Don't use Font.custom(name, size:, relativeTo:) with a family name: no name reaches San Francisco, so it falls
//  back to a serif (Times) — Rep Crew's robot caught it 2026-11-06. ".AppleSystemUIFont" is the name Core Text gives
//  San Francisco itself, so it resolves, and relativeTo: keeps it scaling live with no screen rebuild.

import SwiftUI

enum AppFont {
    private static let sf = ".AppleSystemUIFont"
    static let body = Font.custom(sf, size: 18, relativeTo: .body)
    static let bodyBold = Font.custom(sf, size: 18, relativeTo: .body).weight(.semibold)
    static let heading = Font.custom(sf, size: 22, relativeTo: .title3).weight(.semibold)
    static let title = Font.custom(sf, size: 34, relativeTo: .largeTitle).weight(.bold)
    /// Warnings and fine print ONLY: may go under 18 pt, but must never truncate (always with .fixedSize vertical).
    /// REM: his words, 2026-11-02: "the warning doesnt have to be 18 points it just cant trubcate truncating is like not
    /// posting the warning at all".
    static let finePrint = Font.custom(sf, size: 15, relativeTo: .subheadline)
}
