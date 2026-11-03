//
//  AppFont.swift
//  Legend
//
//  REM: his house rule: 18 pt is the floor for every piece of text. Use these, never .body or .caption.

import SwiftUI

enum AppFont {
    static let body = Font.system(size: 18)
    static let bodyBold = Font.system(size: 18, weight: .semibold)
    static let heading = Font.system(size: 22, weight: .semibold)
    static let title = Font.system(size: 34, weight: .bold)
    /// Warnings and fine print ONLY: may go under 18 pt, but must never truncate (always with .fixedSize vertical).
    /// REM: his words, 2026-11-02: "the warning doesnt have to be 18 points it just cant trubcate truncating is like not
    /// posting the warning at all".
    static let finePrint = Font.system(size: 15)
}
