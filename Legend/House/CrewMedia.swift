//
//  CrewMedia.swift
//  Legend
//
//  Crew Media: the built-in pictures every crew member can use wherever the app picks a picture (profile picture, banner,
//  the challenge photo board, an event poster). Rep Crew's idea, rebuilt the Legend way — not Rep Crew's code.
//  REM: his idea, 2026-10-25 (Rep Crew): "i want to have many images so the crew members can select any of them to use as
//  REM: media anywhere in the app even if they want to use one as an avatar". He makes them in Image Playground and names
//  REM: each file with "a unique name that could be used as a caption" — so the file name IS the caption.
//  REM: ⛔ 11-28 13:5x his word: "Bring everything from repcrew accountability over to the code legend app" · "not the code
//  REM: you are going to contaminate the legend app code with non apple human interface normal settings" — so this is
//  REM: Apple's asset catalog (Assets.xcassets → Crew Media, one data set per picture, byte for byte from Rep Crew's
//  REM: "Crew Media" folder), shown inside Legend's own MediaLibraryScreen grid. Nothing new to learn: it is one more
//  REM: section beside My Media and Clip Art.
//  REM: A new picture: add a data set to Assets.xcassets/Crew Media AND its name to `names`. A missing set is skipped
//  REM: (`all` filters it out), never a blank tile.
//

import SwiftUI

enum CrewMedia {
    /// Alphabetical, the same order as his folder in Finder.
    static let names = [
        "Bathroom Challenge", "Dumbbells", "Exercise", "Female", "Jumping Jacks", "Kettlebells",
        "Male", "Male 2", "Open Water Swim", "Pull Ups", "Running", "Running Man", "Weight Lifting",
    ]

    /// The pictures that are really in the app, in order.
    static var all: [String] { names.filter { data($0) != nil } }

    /// A built-in picture's PNG bytes, the same kind of Data every picture slot already takes.
    static func data(_ name: String) -> Data? {
        NSDataAsset(name: name)?.data
    }
}

/// The built-in pictures as a section of MediaLibraryScreen. In pick mode a tap hands the picture back; otherwise it opens big.
struct CrewMediaSection: View {
    var pick: ((Data) -> Void)? = nil
    let done: () -> Void

    var body: some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 12)], spacing: 12) {
                ForEach(CrewMedia.all, id: \.self) { name in cell(name) }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Crew Media").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            Text("Pictures that come with the app. Anyone can use them.").font(AppFont.body)
        }
    }

    @ViewBuilder
    private func cell(_ name: String) -> some View {
        let label = VStack(spacing: 4) {
            CrewMediaThumb(name: name).frame(height: 110)
            Text(name).font(AppFont.body).lineLimit(1).foregroundStyle(.primary)
        }
        if let pick {
            Button {
                if let data = CrewMedia.data(name) { pick(data); done() }
            } label: { label }
            .buttonStyle(.plain)
            .accessibilityLabel(name)
        } else {
            NavigationLink {
                MenuFrame(page: name) {
                    Section { CrewMediaThumb(name: name).frame(maxWidth: .infinity, minHeight: 240, maxHeight: 420) }
                }
            } label: { label }
            .buttonStyle(.plain)
            .accessibilityLabel(name)
        }
    }
}

struct CrewMediaThumb: View {
    let name: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10).fill(.quaternary)
            if let data = CrewMedia.data(name), let image = BoardImages.cgImage(from: data) {
                Image(decorative: image, scale: 1).resizable().scaledToFit().padding(4)
            }
        }
        .accessibilityHidden(true)
    }
}
