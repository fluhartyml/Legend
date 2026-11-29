//
//  CallerPictures.swift
//  Legend
//
//  A caller's banner with their profile picture on it, at the top of every profile (yours and theirs).
//  REM: his feedback, build 56 (2026-11-02): "Why isn't there a banner image or an avatar profile picture here?"
//  Your own: tap Change Picture / Change Banner under it. Kept in memory once seen, so lists don't refetch.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import CoreGraphics
import PhotosUI
import SwiftUI

@MainActor
final class CallerPictures: ObservableObject {
    static let shared = CallerPictures()
    @Published private(set) var avatars: [String: CGImage] = [:]
    @Published private(set) var banners: [String: CGImage] = [:]
    /// Callers whose profile picture is the Sysop's, not their own (amber 258).
    @Published private(set) var setBySysop: Set<String> = []
    /// Their own picture, kept apart so "Use Their Own Picture" can put it straight back.
    private var ownAvatars: [String: CGImage] = [:]
    private var loaded: Set<String> = []
    /// The signed-in caller's key (Session sets it), so small avatars in lists can load on their own.
    var myKey = ""
    /// The Sysop's key (Session sets it once the board is read). Pictures seen before then are read again, so the
    /// Sysop's picture for someone shows wherever theirs already did.
    var sysop: String? {
        didSet {
            guard sysop != oldValue else { return }
            let seen = loaded
            loaded = []
            Task { for key in seen { await load(key, myKey: myKey) } }
        }
    }

    func load(_ key: String, myKey: String, force: Bool = false) async {
        guard force || !loaded.contains(key) else { return }
        loaded.insert(key)
        async let a = Board.callerPicture(.avatar, of: key, myKey: myKey)
        async let b = Board.callerPicture(.banner, of: key, myKey: myKey)
        let sysop = sysop
        async let s: Data? = sysop == nil ? nil : Board.sysopAvatar(of: key, sysop: sysop!, myKey: myKey)
        ownAvatars[key] = await a.flatMap(BoardImages.cgImage(from:))
        banners[key] = await b.flatMap(BoardImages.cgImage(from:))
        setSysopAvatar(await s.flatMap(BoardImages.cgImage(from:)), for: key)
    }

    func set(_ kind: CallerPictureKind, _ data: Data?, for key: String) {
        let image = data.flatMap(BoardImages.cgImage(from:))
        switch kind {
        case .avatar:
            ownAvatars[key] = image
            if !setBySysop.contains(key) { avatars[key] = image }
        case .banner: banners[key] = image
        }
    }

    /// The Sysop's picture for someone wins over their own; nil puts theirs back.
    func setSysopAvatar(_ image: CGImage?, for key: String) {
        if let image {
            setBySysop.insert(key)
            avatars[key] = image
        } else {
            setBySysop.remove(key)
            avatars[key] = ownAvatars[key]
        }
    }

    func hasOwnAvatar(_ key: String) -> Bool { ownAvatars[key] != nil }
}

struct CallerHeader: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var pictures = CallerPictures.shared
    let key: String
    var avatarSize: CGFloat = 96
    /// REM: amber 253: opens the picture full size (PictureViewer.swift); offered only when there's a picture.
    var onPictureTap: (() -> Void)? = nil
    /// GV-120: your own page — tap the banner or the picture to replace it (touch and hold the picture to open it).
    /// REM: his word 18:3x: "if the crewmember was looking at their profile tab then everything to the crewmember was
    /// REM: editable in place including the banner and avitar".
    var onBannerTap: (() -> Void)? = nil
    var onAvatarTap: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            if let onBannerTap {
                Button(action: onBannerTap) { banner }
                    .buttonStyle(.plain)
                    .accessibilityLabel(pictures.banners[key] == nil ? "Choose Banner" : "Change Banner")
                    .accessibilityIdentifier("bannerInPlace")
            } else {
                banner.accessibilityHidden(true)
            }
            if let onAvatarTap {
                Button(action: onAvatarTap) { avatar }
                    .buttonStyle(.plain)
                    .accessibilityLabel(pictures.avatars[key] == nil ? "Choose Profile Picture" : "Change Profile Picture")
                    .accessibilityIdentifier("avatarInPlace")
                    .contextMenu {
                        if let onPictureTap, pictures.avatars[key] != nil {
                            Button(action: onPictureTap) { Label("Open Picture", systemImage: "arrow.up.left.and.arrow.down.right") }
                        }
                    }
            } else if let onPictureTap, pictures.avatars[key] != nil {
                Button(action: onPictureTap) { avatar }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open Picture")
                    .accessibilityIdentifier("openPicture")
            } else {
                avatar.accessibilityHidden(true)
            }
        }
        .task(id: key) { await pictures.load(key, myKey: session.myKey ?? "") }
    }

    private var banner: some View {
        Group {
            if let banner = pictures.banners[key] {
                Image(decorative: banner, scale: 1).resizable().scaledToFill()
            } else {
                Rectangle().fill(Color.secondary.opacity(0.15))
            }
        }
        .frame(height: 140)
        .frame(maxWidth: .infinity)
        .clipped()
    }

    private var avatar: some View {
        CallerAvatar(key: key, size: avatarSize)
            .overlay(Circle().stroke(Color.primary.opacity(0.08), lineWidth: 4))
            .padding(.top, -avatarSize / 2)
    }
}

/// A round profile picture; a person symbol until they choose one.
struct CallerAvatar: View {
    @ObservedObject private var pictures = CallerPictures.shared
    let key: String
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let avatar = pictures.avatars[key] {
                Image(decorative: avatar, scale: 1).resizable().scaledToFill()
            } else {
                Image(systemName: "person.fill").resizable().scaledToFit().padding(size * 0.22)
                    .foregroundStyle(.secondary)
                    .background(Color.secondary.opacity(0.15))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .task(id: key) { await pictures.load(key, myKey: pictures.myKey) }
    }
}

/// Sysop only, on someone else's page: give them a profile picture, replace theirs, or put theirs back (amber 258).
/// REM: Rep Crew's head-coach section (e16e9d5) — media, camera roll, then the undo — in Legend's own controls. One button
/// per row, no "…" menu (his 11-05 rule). Apple TV can't pick photos, so there it's the Media Library only.
struct SysopPictureButtons: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var pictures = CallerPictures.shared
    let key: String
    @State private var working = false
    @State private var note: String?
    @State private var choosingMedia = false
    #if !os(tvOS)
    @State private var pick: PhotosPickerItem?
    #endif

    private var isSet: Bool { pictures.setBySysop.contains(key) }

    var body: some View {
        Group {
            Text(isSet ? "You set this picture. Everyone sees it in place of theirs, them included."
                 : pictures.hasOwnAvatar(key) ? "As head coach you can show a picture in place of theirs, everywhere on \(Client.place)."
                 : "They have no picture. As head coach you can give them one.")
                .font(AppFont.body).foregroundStyle(.secondary)
            Button { choosingMedia = true } label: {
                Label("Their Picture from Media Library", systemImage: "photo.stack").font(AppFont.bodyBold)
            }
            .disabled(working)
            .accessibilityIdentifier("sysopPictureMedia")
            #if !os(tvOS)
            PhotosPicker(selection: $pick, matching: .images) {
                Label("Choose Their Picture", systemImage: "person.crop.circle.badge.plus").font(AppFont.bodyBold)
            }
            .disabled(working)
            .accessibilityIdentifier("sysopPicturePhotos")
            .onChange(of: pick) { _, item in picked(item) }
            #endif
            if isSet {
                Button(role: .destructive) { Task { await save(nil) } } label: {
                    Label(pictures.hasOwnAvatar(key) ? "Use Their Own Picture" : "Remove Their Picture",
                          systemImage: "arrow.uturn.backward").font(AppFont.bodyBold)
                }
                .disabled(working)
                .accessibilityIdentifier("sysopPictureUndo")
            }
            if working { ProgressView() }
            if let note { Text(note).font(AppFont.body).foregroundStyle(.secondary) }
        }
        .sheet(isPresented: $choosingMedia) {
            NavigationStack {
                MediaLibraryScreen(page: "Choose Their Picture", libraries: [.system, .clipArt, .user]) { data in
                    choosingMedia = false
                    Task { await save(data) }
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { choosingMedia = false }.font(AppFont.body)
                    }
                }
            }
            #if os(macOS)
            .frame(minWidth: 560, idealWidth: 640, minHeight: 560, idealHeight: 680)
            #endif
        }
    }

    #if !os(tvOS)
    private func picked(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            pick = nil
            guard let data, let ready = BoardImages.prepared(data) else {
                note = "That picture couldn't be used. Try another."
                return
            }
            await save(ready)
            // Kept in the Sysop's My Media too, like every upload (his "yes add it", 2026-11-02).
            _ = try? await Board.addMedia(.user, title: "Profile Picture", data: ready)
        }
    }
    #endif

    private func save(_ data: Data?) async {
        working = true
        note = nil
        do {
            try await Board.saveSysopAvatar(data, for: key)
            pictures.setSysopAvatar(data.flatMap(BoardImages.cgImage(from:)), for: key)
            note = data == nil ? "Their own picture shows again." : "Saved. Everyone on \(Client.place) sees it."
            session.log(data == nil ? "%UN took off a crew member's profile picture" : "%UN set a crew member's profile picture")
        } catch {
            note = Board.explain(error)
        }
        working = false
    }
}

/// Your own: change or remove your picture and banner.
struct CallerPictureButtons: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var pictures = CallerPictures.shared
    @State private var working = false
    @State private var note: String?
    /// Which picture the Media Library sheet is choosing, while it's open.
    @State private var choosingMedia: CallerPictureKind?
    /// GV-120: set by a tap on the banner or picture itself; opens Photos for that one.
    var request: Binding<CallerPictureKind?> = .constant(nil)
    #if !os(tvOS)
    @State private var avatarPick: PhotosPickerItem?
    @State private var bannerPick: PhotosPickerItem?
    #endif

    // REM: HIS WORD 2026-11-28 ~18:05 (via Grok 18:11, build 272 Profile): the five photo buttons fold into ONE Edit
    // REM: menu "so nothing is hit by accident", the way Contacts and Settings → Apple Account do it. A tap on the picture
    // REM: or banner itself still opens Photos for that one (GV-120). His rule the same evening: "bring everything over
    // REM: BUT just in idea and not in code" — Apple's standard Menu, nothing hand-tailored.
    var body: some View {
        let key = session.myKey ?? ""
        Group {
            #if os(tvOS)
            Text("Upload new pictures from Rep Crew Accountability on an iPhone, iPad or Mac.").font(AppFont.body).foregroundStyle(.secondary)
            #else
            Menu {
                Section("Profile Picture") {
                    Button { request.wrappedValue = .avatar } label: {
                        Label(pictures.avatars[key] == nil ? "Choose from Photos" : "Change from Photos", systemImage: "photo.on.rectangle")
                    }
                    // REM: his "yes add it" (2026-11-02): profile pictures and banners use the media engine — My Media and
                    // the Sysop's Clip Art — and every upload is kept in My Media.
                    Button { choosingMedia = .avatar } label: { Label("Choose from Media Library", systemImage: "photo.stack") }
                    if pictures.avatars[key] != nil {
                        Button(role: .destructive) { Task { await save(nil, .avatar) } } label: {
                            Label("Remove Profile Picture", systemImage: "trash")
                        }
                    }
                }
                Section("Banner") {
                    Button { request.wrappedValue = .banner } label: {
                        Label(pictures.banners[key] == nil ? "Choose from Photos" : "Change from Photos", systemImage: "photo.on.rectangle")
                    }
                    Button { choosingMedia = .banner } label: { Label("Choose from Media Library", systemImage: "photo.stack") }
                    if pictures.banners[key] != nil {
                        Button(role: .destructive) { Task { await save(nil, .banner) } } label: {
                            Label("Remove Banner", systemImage: "trash")
                        }
                    }
                }
            } label: {
                Label("Edit Pictures", systemImage: "pencil").font(AppFont.bodyBold)
            }
            .disabled(working)
            .accessibilityIdentifier("editPictures")
            .photosPicker(isPresented: asked(.avatar), selection: $avatarPick, matching: .images)
            .onChange(of: avatarPick) { _, item in pick(item, .avatar) { avatarPick = nil } }
            .photosPicker(isPresented: asked(.banner), selection: $bannerPick, matching: .images)
            .onChange(of: bannerPick) { _, item in pick(item, .banner) { bannerPick = nil } }
            #endif
            if working { ProgressView() }
            if let note { Text(note).font(AppFont.body).foregroundStyle(.secondary) }
        }
        .sheet(item: $choosingMedia) { kind in
            NavigationStack {
                MediaLibraryScreen(page: kind == .avatar ? "Choose a Profile Picture" : "Choose a Banner",
                                   libraries: [.user, .clipArt]) { data in
                    choosingMedia = nil
                    Task { await save(data, kind) }
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { choosingMedia = nil }.font(AppFont.body)
                    }
                }
            }
            #if os(macOS)
            .frame(minWidth: 560, idealWidth: 640, minHeight: 560, idealHeight: 680)
            #endif
        }
    }

    #if !os(tvOS)
    /// True while a tap in place asked for this picture; closing Photos clears it.
    private func asked(_ kind: CallerPictureKind) -> Binding<Bool> {
        Binding(get: { request.wrappedValue == kind }, set: { if !$0, request.wrappedValue == kind { request.wrappedValue = nil } })
    }

    private func pick(_ item: PhotosPickerItem?, _ kind: CallerPictureKind, clear: @escaping () -> Void) {
        guard let item else { return }
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            clear()
            guard let data, let ready = BoardImages.prepared(data) else {
                note = "That picture couldn't be used. Try another."
                return
            }
            await save(ready, kind)
            // Kept in My Media too, so it can be picked again later.
            _ = try? await Board.addMedia(.user, title: kind == .avatar ? "Profile Picture" : "Banner", data: ready)
        }
    }
    #endif

    private func save(_ data: Data?, _ kind: CallerPictureKind) async {
        guard let key = session.myKey else { return }
        working = true
        note = nil
        do {
            try await Board.saveCallerPicture(kind, data, myKey: key)
            pictures.set(kind, data, for: key)
            note = data == nil ? "Removed." : "Saved. Everyone on \(Client.place) sees it."
            // REM: his words, 2026-11-03: "when a user changes their profile picture or banner i want it to show up as a
            // post from that user". A copy goes in the post. Removing a picture posts nothing. If the post fails, the
            // picture is still saved, so the failure is logged rather than shown as a failed save.
            if let data, let me = session.me {
                let text = kind == .avatar ? "Changed their profile picture." : "Changed their banner."
                do {
                    try await Board.post(text, image: data, pictureOf: kind.recordName(key), handle: me.handle, myKey: key)
                    session.log("%UN posted: \"\(text)\"")
                } catch {
                    session.log("%UN changed a picture; the post about it failed: \(Board.explain(error))")
                }
            }
        } catch {
            note = Board.explain(error)
        }
        working = false
    }
}
