//
//  PhoneOnly.swift
//  Legend
//
//  iPhone-only settings (keyboards, capitals, inline titles, Edit buttons) in one place, so the same
//  screens build for the Mac too. On the Mac each one simply does nothing.
//  REM: his word 2026-10-31: "can you add mac os platform and archive it to app store connect?"
//  Kept in Survey/ so the survey module stays portable on its own.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// Which keyboard an iPhone shows for a field.
enum PhoneKeyboard { case numberPad, decimalPad, emailAddress, url }

/// How an iPhone capitalizes what's typed.
enum PhoneCaps { case never, words, characters }

extension View {
    /// The small centered title on iPhone; the Mac's normal title elsewhere.
    @ViewBuilder func inlineTitleOnPhone() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    @ViewBuilder func phoneKeyboard(_ kind: PhoneKeyboard) -> some View {
        #if os(iOS)
        switch kind {
        case .numberPad: keyboardType(.numberPad)
        case .decimalPad: keyboardType(.decimalPad)
        case .emailAddress: keyboardType(.emailAddress)
        case .url: keyboardType(.URL)
        }
        #else
        self
        #endif
    }

    @ViewBuilder func capitalizeOnPhone(_ caps: PhoneCaps) -> some View {
        #if os(iOS)
        switch caps {
        case .never: textInputAutocapitalization(.never)
        case .words: textInputAutocapitalization(.words)
        case .characters: textInputAutocapitalization(.characters)
        }
        #else
        self
        #endif
    }

    /// A picker that opens as its own page on iPhone; a pop-up menu on the Mac.
    @ViewBuilder func navigationLinkPickerOnPhone() -> some View {
        #if os(iOS)
        pickerStyle(.navigationLink)
        #else
        pickerStyle(.menu)
        #endif
    }
}

/// The Edit button on iPhone. On the Mac, rows reorder by dragging and delete from the keyboard, so none is needed.
struct EditButtonOnPhone: View {
    var body: some View {
        #if os(iOS)
        EditButton()
        #else
        EmptyView()
        #endif
    }
}

extension Color {
    /// One color for light mode and another for dark, on both platforms.
    static func lightDark(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
        #if canImport(UIKit)
        Color(UIColor { $0.userInterfaceStyle == .dark
            ? UIColor(red: dark.0, green: dark.1, blue: dark.2, alpha: 1)
            : UIColor(red: light.0, green: light.1, blue: light.2, alpha: 1) })
        #else
        Color(NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: dark.0, green: dark.1, blue: dark.2, alpha: 1)
            : NSColor(red: light.0, green: light.1, blue: light.2, alpha: 1) })
        #endif
    }
}
