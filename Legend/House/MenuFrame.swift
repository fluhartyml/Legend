//
//  MenuFrame.swift
//  Legend
//
//  Every menu screen wears this frame: the System Name on top, the page's name under it.
//  REM: his TestFlight note, 2026-10-30 06:59: "Parent frame should be bbs name then the page name."
//  REM: his word, 2026-10-30: the title "should be two lines" instead of being cut off ("The S…").
//  REM: his word, 2026-10-30: "the main font should be black so its readable on the white background".
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

/// Caller movements for the Sysop Log: Session sets this while a caller is on the board.
/// REM: his words, 2026-11-02: "i used to love reading the sysop log every day because it would show message titles and one
/// liners all kinds of user movements".
@MainActor enum Movements {
    static var opened: ((String) -> Void)?
}

struct MenuFrame<Rows: View>: View {
    let page: String
    /// The menu's picture, left of the title block (his word, 2026-11-01). Nil, or a slot with no picture: none.
    var image: BoardImageSlot? = nil
    /// Menu Editor only: an empty slot shows a square placeholder so the Sysop sees where the picture goes.
    /// REM: his word, 2026-11-01: "a square placeholder with an image glyph ... to the left of the menu title if no
    /// picture is present ... the place holder only shows in the menu editor". Real menus never show it.
    var placeholder = false
    /// With no picture, this glyph stands in for it, large: the same glyph as the row that opens this menu.
    // REM: his word, 2026-11-01: "to encourage continuity glyphs used to represent the menue item are also the glyph used
    // to the image in the left of the menu title and board name. so if you have an image defined in the menu editor then
    // the menu command that links to the menu has a smaill image the size of a glyph" · "yes build it".
    var glyph: String? = nil
    @ObservedObject private var systemName = SystemName.shared
    @ObservedObject private var images = BoardImages.shared
    @ViewBuilder let rows: Rows

    init(page: String, image: BoardImageSlot? = nil, glyph: String? = nil, placeholder: Bool = false,
         @ViewBuilder rows: () -> Rows) {
        self.page = page; self.image = image; self.glyph = glyph; self.placeholder = placeholder; self.rows = rows()
    }

    @ViewBuilder private var headerPicture: some View {
        if let image {
            if images.image(image) == nil, let glyph {
                Image(systemName: glyph)
                    .font(.largeTitle)
                    .foregroundStyle(.primary)
                    .frame(width: 88, height: 88)
                    .accessibilityHidden(true)
            } else if placeholder && images.image(image) == nil {
                PicturePlaceholder().frame(width: 88, height: 88)
            } else {
                BoardImageView(slot: image).frame(maxWidth: 88, maxHeight: 88)
            }
        } else if let glyph {
            // A screen with no picture slot of its own (like the Link Tree Menu) still wears its glyph.
            Image(systemName: glyph)
                .font(.largeTitle)
                .foregroundStyle(.primary)
                .frame(width: 88, height: 88)
                .accessibilityHidden(true)
        }
    }

    private var headerText: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(systemName.name).font(AppFont.title).foregroundStyle(.primary)
            BuildLine()
            Text(page).font(AppFont.heading).foregroundStyle(.secondary)
        }
    }

    var body: some View {
        // REM: Amber 03.001 / 03.002, LOCKED. His words: "Discuss this screen" and "Should resize automatically relative to
        // REM: screensize"; then "my november 19th was not in alignment with todays rule. HIG is the tie breaker over me".
        // REM: Locked: Apple's standard large navigation title "Home" (every menu gets its own page name the same way),
        // REM: which fits and wraps by whole words at every text size. The house icon, the app name and the build line
        // REM: leave the screen (the tab and the app icon already say both; the build is in Settings and About, and the
        // REM: board's motto is in About). Only the Menu Editor keeps the picture slot, because that is where the Head
        // REM: Coach sees where a menu's picture goes.
        List {
            if placeholder {
                Section {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 14) {
                            headerPicture
                            headerText
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            headerPicture
                            headerText
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
                }
            }
            rows
        }
        .navigationTitle(page)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        #endif
        // The Sysop's own log pages aren't logged, so watching doesn't fill the log with itself.
        .onAppear { if !["Reports", "Head Coach Log"].contains(page) { Movements.opened?(page) } }
    }
}

/// The lines right under the board's name on every screen: the board's tagline, then the build while Legend is being
/// tested. An App Store copy shows the tagline only.
/// REM: his TestFlight note, 2026-10-30 21:41 (build 16): "I don't see a build number in an obvious location" · his word:
/// "yes put it under legend app on every screen". Standing order: every build on his devices shows its commit number.
/// REM: his word, 2026-10-31: "for distrobution i want that line to be a configurable tag line or motto".
/// REM: his word, 2026-11-01: "move the tag line above the build bellow the board name". The tagline shows in every
/// copy now, under the board name; Xcode and TestFlight copies add the build line under it.
struct BuildLine: View {
    @ObservedObject private var distribution = Distribution.shared
    @ObservedObject private var systemName = SystemName.shared

    var body: some View {
        if !systemName.tagline.isEmpty {
            Text(systemName.tagline)
                .font(AppFont.body)
                .foregroundStyle(.secondary)
        }
        if !distribution.isAppStore {
            BuildStampText()
        }
    }
}

/// The empty square the Menu Editor shows where a menu's picture will go.
struct PicturePlaceholder: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 12)
            .strokeBorder(.secondary, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            .background(RoundedRectangle(cornerRadius: 12).fill(.secondary.opacity(0.12)))
            .overlay(Image(systemName: "photo").font(.title).foregroundStyle(.secondary))
            .accessibilityLabel("No picture yet")
    }
}

/// "Build N · commit" — test copies only (Xcode, TestFlight); nothing in an App Store copy.
// REM: his word 2026-12-15 07:5x: "yes fix the Legend build number everywhere" — App Store copies never show build or commit.
struct BuildStampText: View {
    @ObservedObject private var distribution = Distribution.shared

    var body: some View {
        if !distribution.isAppStore {
            Text("Build \(BuildStamp.number) · \(BuildStamp.commit)")
                .font(AppFont.body)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}

/// A menu command: black text, an icon, and the Renegade command it plays in gray.
struct MenuRow: View {
    let title: String
    let icon: String
    var renegade: String = ""
    /// The picture of the menu this row opens; when it's set, it takes the glyph's place at glyph size.
    var picture: BoardImageSlot? = nil
    @ObservedObject private var images = BoardImages.shared
    // REM: Amber 03.017 (LOCKED), Michael Dec 13: "the two letter orphaned words were menu commands left over from the legend bbs app", so they
    // REM: come out everywhere. The codes stay in the data (renegade:) but are never drawn, so Expert mode, which hid them, is gone too (03.020).

    var body: some View {
        HStack(spacing: 14) {
            if let picture, let image = images.image(picture) {
                image.resizable().scaledToFit()
                    .frame(width: 30, height: 30)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .accessibilityHidden(true)
            } else {
                Image(systemName: icon).font(AppFont.heading).frame(width: 30)
            }
            Text(title).font(AppFont.bodyBold).foregroundStyle(.primary)
            Spacer()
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
