//
//  BoardImages.swift
//  Legend
//
//  Every picture Legend shows. Each ships with the app as a starting picture, and the Sysop can swap in their own
//  from System Info; everyone on that board sees it.
//  ⛔ REM: HIS PRINCIPLE, 2026-10-31: "all the images we use are or should be user replaceable configuration is what
//  makes this app belong to the users". A new picture anywhere in Legend is a new Slot here, never a fixed asset.
//  REM: his word, 2026-10-31: "in my downloads is the hero image for the legend appp. i want it choosable by the sysop"
//  · "take the legend logo and relocate it to the left of legend app shuttle logo and make this shuttle login image
//  almost as big as it is if not larger" · "if we make that whole section configurable yes it probably will be".
//  REM: this device keeps the last picture it saw for each slot, so the Shuttle shows them before anyone signs in.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import Combine
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// One replaceable picture.
enum BoardImageSlot: String, CaseIterable, Identifiable {
    /// The small picture left of the board name on the Shuttle. Ships as his crown (byte for byte).
    case logo
    /// The big picture on the Shuttle. Ships as his Image Playground "shuttle login" cockpit (byte for byte).
    case hero
    /// Each menu's picture, left of the board name, build and menu name.
    /// REM: his word, 2026-11-01: "for every menu we work on i will give you an image to place to the left of legend app,
    /// build, XXXX menu" · "all images are sysop configurable". Only the Menu Editor ships with one (his monitor picture,
    /// byte for byte); the rest start empty until he gives each one.
    case menuHome, menuMessage, menuDoors, menuFiles, menuUsers, menuSysop, menuEditor

    var id: String { rawValue }

    /// A menu's picture (set in the Menu Editor), not one of System Info's.
    var isMenu: Bool { rawValue.hasPrefix("menu") }

    /// The picture that ships in the app; nil = none until the Sysop picks one.
    var starterAsset: String? {
        switch self {
        // REM: 2026-11-11: the Legend crown is Legend's; the Rep Crew client shows no starter logo until the Head Coach picks one.
        case .logo: return Client.isRepCrew ? nil : "LegendLogo"
        case .hero: return "ShuttleDefault"
        case .menuEditor: return "MenuEditorDefault"
        default: return nil
        }
    }

    /// What the picker calls it.
    var label: String {
        switch self {
        case .logo: return "Logo"
        case .hero: return "Welcome Picture"
        default: return "Menu Picture"
        }
    }

    var footer: String {
        switch self {
        case .logo: return "Shown left of the crew name on the Welcome Screen."
        case .hero: return "Shown big on the Welcome Screen."
        default: return "Shown left of the system name at the top of this menu."
        }
    }

    /// The CloudKit record that holds the Sysop's picture.
    var recordName: String { "image-\(rawValue)" }
}

@MainActor
final class BoardImages: ObservableObject {
    static let shared = BoardImages()

    /// The Sysop's pictures. A missing slot uses the picture that ships with Legend.
    @Published private(set) var custom: [BoardImageSlot: CGImage] = [:]

    private static func cacheURL(_ slot: BoardImageSlot) -> URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("board-image-\(slot.rawValue)")
    }

    private init() {
        for slot in BoardImageSlot.allCases {
            if let data = try? Data(contentsOf: Self.cacheURL(slot)), let image = Self.cgImage(from: data) {
                custom[slot] = image
            }
        }
    }

    /// The board's picture for a slot changed (or was read for the first time): show it and remember it.
    func set(_ slot: BoardImageSlot, _ data: Data?) {
        if let data, let image = Self.cgImage(from: data) {
            custom[slot] = image
            try? data.write(to: Self.cacheURL(slot), options: .atomic)
        } else {
            custom[slot] = nil
            try? FileManager.default.removeItem(at: Self.cacheURL(slot))
        }
    }

    func image(_ slot: BoardImageSlot) -> Image? {
        if let custom = custom[slot] { return Image(decorative: custom, scale: 1) }
        return slot.starterAsset.map { Image($0) }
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

/// A board picture, drawn to fit.
struct BoardImageView: View {
    @ObservedObject private var images = BoardImages.shared
    let slot: BoardImageSlot

    var body: some View {
        if let image = images.image(slot) {
            image
                .resizable()
                .scaledToFit()
                .accessibilityHidden(true)
        }
    }
}

/// The Shuttle's big picture.
struct HeroView: View {
    var maxHeight: CGFloat = 520

    var body: some View {
        BoardImageView(slot: .hero)
            .frame(maxWidth: .infinity, minHeight: min(220, maxHeight), maxHeight: maxHeight)
            // REM: his screen, build 29 on the Mac: the Shuttle's Spacer squeezed the hero to a postage stamp.
            // The hero takes its room first; the empty space gives way.
            .layoutPriority(1)
    }
}
