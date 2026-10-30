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
}
