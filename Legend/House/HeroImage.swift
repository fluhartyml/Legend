//
//  HeroImage.swift
//  Legend
//
//  The board's hero picture, shown big on the Shuttle Logon. Every copy of Legend starts with the shuttle cockpit
//  that ships in the app; the Sysop can swap in their own from System Info, and everyone on that board sees it.
//  REM: his word, 2026-10-31 21:3x: "take the legend logo and relocate it to the left of legend app shuttle logo and make
//  this shuttle login image almost as big as it is if not larger" — the crown is now LegendLogo (beside the title);
//  his Image Playground "shuttle login" picture (1024², byte for byte) is ShuttleDefault, the hero.
//  REM: his word, 2026-10-31: "in my downloads is the hero image for the legend appp. i want it choosable by the sysop
//  that downloads this app from the app store" · "yes build it". The shipped picture is his, copied byte for byte.
//  REM: like the board name, this device keeps the last hero it saw, so the Shuttle shows it before anyone signs in.

import Combine
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class HeroImage: ObservableObject {
    static let shared = HeroImage()

    /// The Sysop's picture, or nil for the one that ships with Legend.
    @Published private(set) var custom: CGImage?

    private static var cacheURL: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("hero-image")
    }

    private init() {
        if let data = try? Data(contentsOf: Self.cacheURL) { custom = Self.cgImage(from: data) }
    }

    /// The board's hero changed (or was read for the first time): show it and remember it.
    func set(_ data: Data?) {
        if let data, let image = Self.cgImage(from: data) {
            custom = image
            try? data.write(to: Self.cacheURL, options: .atomic)
        } else {
            custom = nil
            try? FileManager.default.removeItem(at: Self.cacheURL)
        }
    }

    /// What every screen draws.
    var image: Image {
        if let custom { return Image(decorative: custom, scale: 1) }
        return Image("ShuttleDefault")
    }

    nonisolated static func cgImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// A picked picture, made ready for iCloud: at most 2048 pixels on its long side, saved as PNG.
    /// REM: phone photos run 12–48 MP; nobody needs that on a logon screen, and every user downloads it.
    nonisolated static func prepared(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2048,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return out as Data
    }
}

/// The hero, as the Shuttle shows it.
struct HeroView: View {
    @ObservedObject private var hero = HeroImage.shared
    var maxHeight: CGFloat = 520

    var body: some View {
        hero.image
            .resizable()
            .scaledToFit()
            .frame(maxWidth: .infinity, minHeight: min(220, maxHeight), maxHeight: maxHeight)
            // REM: his screen, build 29 on the Mac: the Shuttle's Spacer squeezed the hero to a postage stamp.
            // The hero takes its room first; the empty space gives way.
            .layoutPriority(1)
            .accessibilityHidden(true)
    }
}
