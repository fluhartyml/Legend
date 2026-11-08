//
//  ButtonBlue.swift
//  Legend
//
//  REM: amber line 203, settled 2026-11-08 by his "legend bbs is the tie breaker": Legend keeps its own color (Apple's
//  REM: system blue) and takes only Rep Crew's RULE (its build 225): a deeper shade on buttons that carry words, so the
//  REM: words pass contrast. System blue behind white text is about 4:1 — short of the 4.5:1 that 18 pt regular text
//  REM: needs. These are Apple's own Increase Contrast blues, so the look stays Legend's. The accent itself is unchanged.

import SwiftUI

enum ButtonBlue {
    /// Behind white text (.borderedProminent): one deep blue in light and dark mode, about 7:1 with white.
    static let filled = Color(red: 0.0, green: 0.25, blue: 0.87)
    /// For blue text on a pale tint (.bordered): deep blue in light mode, bright blue in dark mode.
    static let text = adaptive(light: (0.0, 0.25, 0.87), dark: (0.25, 0.61, 1.0))

    private static func adaptive(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
        #if os(macOS)
        return Color(NSColor(name: nil) { appearance in
            let c = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1)
        })
        #else
        return Color(UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
        })
        #endif
    }
}
