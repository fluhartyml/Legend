//
//  MenuFrame.swift
//  Legend
//
//  Every menu screen wears this frame: the System Name on top, the page's name under it.
//  REM: his TestFlight note, 2026-10-30 06:59: "Parent frame should be bbs name then the page name."
//  REM: his word, 2026-10-30: the title "should be two lines" instead of being cut off ("The S…").
//  REM: his word, 2026-10-30: "the main font should be black so its readable on the white background".

import SwiftUI

struct MenuFrame<Rows: View>: View {
    let page: String
    /// The menu's picture, left of the title block (his word, 2026-11-01). Nil, or a slot with no picture: none.
    var image: BoardImageSlot? = nil
    @ObservedObject private var systemName = SystemName.shared
    @ViewBuilder let rows: Rows

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    if let image { BoardImageView(slot: image).frame(maxWidth: 88, maxHeight: 88) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(systemName.name).font(AppFont.title).foregroundStyle(.primary)
                        BuildLine()
                        Text(page).font(AppFont.heading).foregroundStyle(.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
            }
            rows
        }
        .inlineTitleOnPhone()
    }
}

/// The line right under the board's name on every screen: the build while Legend is being tested, the board's
/// tagline once it's an App Store copy.
/// REM: his TestFlight note, 2026-10-30 21:41 (build 16): "I don't see a build number in an obvious location" · his word:
/// "yes put it under legend app on every screen". Standing order: every build on his devices shows its commit number.
/// REM: his word, 2026-10-31: "where it says build 30 that is development but for distrobution i want that line to be a
/// configurable tag line or motto". Xcode and TestFlight copies keep the build line (the standing order); only an App
/// Store copy shows the tagline, and System Info still shows its build.
struct BuildLine: View {
    @ObservedObject private var distribution = Distribution.shared
    @ObservedObject private var systemName = SystemName.shared

    var body: some View {
        if distribution.isAppStore {
            if !systemName.tagline.isEmpty {
                Text(systemName.tagline)
                    .font(AppFont.body)
                    .foregroundStyle(.secondary)
            }
        } else {
            BuildStampText()
        }
    }
}

/// "Build N · commit", always.
struct BuildStampText: View {
    var body: some View {
        Text("Build \(BuildStamp.number) · \(BuildStamp.commit)")
            .font(AppFont.body)
            .foregroundStyle(.secondary)
            .monospacedDigit()
    }
}

/// A menu command: black text, an icon, and the Renegade command it plays in gray.
struct MenuRow: View {
    let title: String
    let icon: String
    var renegade: String = ""

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(AppFont.heading).frame(width: 30)
            Text(title).font(AppFont.bodyBold).foregroundStyle(.primary)
            Spacer()
            if !renegade.isEmpty {
                Text(renegade).font(AppFont.body).foregroundStyle(.secondary).monospaced()
            }
        }
        .padding(.vertical, 4)
    }
}

/// R&D ONLY. A command that's planned but not built yet: shown so the tree can be walked, not tappable.
/// REM: his exception, 2026-10-30, Legend only: "sandbox research and development only allow the exception of
/// the rule no placeholders or fake buttons for this app we are working on today". Each one becomes a real
/// NavigationLink the day its screen is built.
struct PlannedRow: View {
    let title: String
    let icon: String
    var renegade: String = ""

    var body: some View {
        MenuRow(title: title, icon: icon, renegade: renegade)
            .opacity(0.45)
            .accessibilityLabel("\(title), not built yet")
    }
}
