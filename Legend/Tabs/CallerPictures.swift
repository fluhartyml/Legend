//
//  CallerPictures.swift
//  Legend
//
//  A caller's banner with their profile picture on it, at the top of every profile (yours and theirs).
//  REM: his feedback, build 56 (2026-11-02): "Why isn't there a banner image or an avatar profile picture here?"
//  Your own: tap Change Picture / Change Banner under it. Kept in memory once seen, so lists don't refetch.

import CoreGraphics
import PhotosUI
import SwiftUI

@MainActor
final class CallerPictures: ObservableObject {
    static let shared = CallerPictures()
    @Published private(set) var avatars: [String: CGImage] = [:]
    @Published private(set) var banners: [String: CGImage] = [:]
    private var loaded: Set<String> = []
    /// The signed-in caller's key (Session sets it), so small avatars in lists can load on their own.
    var myKey = ""

    func load(_ key: String, myKey: String, force: Bool = false) async {
        guard force || !loaded.contains(key) else { return }
        loaded.insert(key)
        async let a = Board.callerPicture(.avatar, of: key, myKey: myKey)
        async let b = Board.callerPicture(.banner, of: key, myKey: myKey)
        avatars[key] = await a.flatMap(BoardImages.cgImage(from:))
        banners[key] = await b.flatMap(BoardImages.cgImage(from:))
    }

    func set(_ kind: CallerPictureKind, _ data: Data?, for key: String) {
        let image = data.flatMap(BoardImages.cgImage(from:))
        switch kind {
        case .avatar: avatars[key] = image
        case .banner: banners[key] = image
        }
    }
}

struct CallerHeader: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var pictures = CallerPictures.shared
    let key: String
    var avatarSize: CGFloat = 96
    /// REM: amber 253: opens the picture full size (PictureViewer.swift); offered only when there's a picture.
    var onPictureTap: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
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
            .accessibilityHidden(true)
            if let onPictureTap, pictures.avatars[key] != nil {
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

/// Your own: change or remove your picture and banner.
struct CallerPictureButtons: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var pictures = CallerPictures.shared
    @State private var working = false
    @State private var note: String?
    /// Which picture the Media Library sheet is choosing, while it's open.
    @State private var choosingMedia: CallerPictureKind?
    #if !os(tvOS)
    @State private var avatarPick: PhotosPickerItem?
    @State private var bannerPick: PhotosPickerItem?
    #endif

    var body: some View {
        let key = session.myKey ?? ""
        Group {
            pickers(key)
            // REM: his "yes add it" (2026-11-02): profile pictures and banners use the media engine — My Media and
            // the Sysop's Clip Art — and every upload is kept in My Media.
            Button { choosingMedia = .avatar } label: {
                Label("Profile Picture from Media Library", systemImage: "photo.stack").font(AppFont.bodyBold)
            }
            .disabled(working)
            Button { choosingMedia = .banner } label: {
                Label("Banner from Media Library", systemImage: "photo.stack").font(AppFont.bodyBold)
            }
            .disabled(working)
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

    @ViewBuilder
    private func pickers(_ key: String) -> some View {
        #if os(tvOS)
        Text("Upload new pictures from Legend on an iPhone, iPad or Mac.").font(AppFont.body).foregroundStyle(.secondary)
        #else
        PhotosPicker(selection: $avatarPick, matching: .images) {
            Label(pictures.avatars[key] == nil ? "Choose Profile Picture" : "Change Profile Picture", systemImage: "person.crop.circle")
                .font(AppFont.bodyBold)
        }
        .disabled(working)
        .onChange(of: avatarPick) { _, item in pick(item, .avatar) { avatarPick = nil } }
        PhotosPicker(selection: $bannerPick, matching: .images) {
            Label(pictures.banners[key] == nil ? "Choose Banner" : "Change Banner", systemImage: "rectangle.on.rectangle")
                .font(AppFont.bodyBold)
        }
        .disabled(working)
        .onChange(of: bannerPick) { _, item in pick(item, .banner) { bannerPick = nil } }
        if pictures.avatars[key] != nil || pictures.banners[key] != nil {
            Menu {
                if pictures.avatars[key] != nil { Button("Remove Profile Picture", role: .destructive) { Task { await save(nil, .avatar) } } }
                if pictures.banners[key] != nil { Button("Remove Banner", role: .destructive) { Task { await save(nil, .banner) } } }
            } label: {
                Label("Remove…", systemImage: "trash").font(AppFont.body)
            }
            .disabled(working)
        }
        #endif
    }

    #if !os(tvOS)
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
            note = data == nil ? "Removed." : "Saved. Everyone on the system sees it."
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
