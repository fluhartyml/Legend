//
//  Media.swift
//  Legend
//
//  The media engine: every picture Legend curates, in three libraries.
//  · System Media — the board's own BBS-themed imagery. The Sysop's alone; it dresses the menus, the Shuttle, the logo.
//  · Clip Art — added by the Sysop, usable by the Sysop AND by users.
//  · My Media — each user's own pictures.
//  REM: his words, 2026-11-01: "we need a media engine to curate all media and separate system media from user media like
//  (metephoraval) clip art can be accesssed by both but proprietary BBS themed imagery is separate" · "build the media engine".
//  REM: pictures first. His earlier media list (2026-10-30): Apple Music share links, pictures, short sound effects,
//  PDFs; no video or full audio files. The other kinds join as their own steps.
//  REM: every System Media and Clip Art item can carry a "who sees it" rule (his 2026-11-01 ruling: content and
//  commands both), e.g. "not X" on mature clip art.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

enum MediaLibrary: String, Codable, CaseIterable, Identifiable {
    case system, clipArt, user
    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "System Media"
        case .clipArt: return "Clip Art"
        case .user: return "My Media"
        }
    }

    var footer: String {
        switch self {
        case .system: return "The system's own pictures. Only the head coach sees and uses these."
        case .clipArt: return "Pictures the head coach shares. The head coach and crew members can both use them."
        case .user: return "Your own pictures."
        }
    }
}

struct MediaItem: Identifiable, Equatable {
    let id: String
    let library: MediaLibrary
    var title: String
    /// Who sees it (AccessRule). Empty = everyone who can open its library.
    var rule: String
    var added: Date?
}

/// Pictures already read this run, so scrolling a library doesn't fetch them twice.
@MainActor
final class MediaCache: ObservableObject {
    static let shared = MediaCache()
    @Published private(set) var data: [String: Data] = [:]

    func load(_ id: String) async {
        guard data[id] == nil, let read = try? await Board.mediaData(id) else { return }
        data[id] = read
    }

    func put(_ id: String, _ value: Data) { data[id] = value }
}

/// A media item's picture, read when it comes on screen.
struct MediaThumb: View {
    let id: String
    @ObservedObject private var cache = MediaCache.shared

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10).fill(.quaternary)
            if let data = cache.data[id], let image = BoardImages.cgImage(from: data) {
                Image(decorative: image, scale: 1).resizable().scaledToFit().padding(4)
            } else {
                ProgressView()
            }
        }
        .task { await cache.load(id) }
    }
}

/// One or more libraries, as a grid. Pick mode: tapping a picture hands it back (used by every picture slot).
struct MediaLibraryScreen: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    let page: String
    let libraries: [MediaLibrary]
    var pick: ((Data) -> Void)? = nil

    @State private var items: [MediaLibrary: [MediaItem]] = [:]
    @State private var loading = true
    @State private var problem: String?

    var body: some View {
        MenuFrame(page: page) {
            if loading {
                Section { ProgressView() }
            }
            // REM: 11-28 his "Bring everything from repcrew accountability over": Rep Crew's built-in Crew Media pictures,
            // REM: everywhere a picture is picked or browsed (CrewMedia.swift).
            CrewMediaSection(pick: pick) { dismiss() }
            ForEach(libraries) { library in
                let shown = (items[library] ?? []).filter { library == .user || session.passes($0.rule) }
                Section {
                    if !loading && shown.isEmpty {
                        EmptyLine("Nothing here yet.", icon: "photo.on.rectangle")
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 12)], spacing: 12) {
                        ForEach(shown) { item in cell(item) }
                    }
                    .padding(.vertical, 4)
                    if pick == nil, canAdd(library) {
                        MediaAddButtons(library: library) { added in items[library, default: []].insert(added, at: 0) }
                    }
                } header: {
                    Text(library.label).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                } footer: {
                    Text(library.footer).font(AppFont.body)
                }
            }
            // The central media engine: the Sysop's Media Library also holds every caller's pictures and uploads.
            if pick == nil, libraries.contains(.system), session.can(.moderateMedia) {
                CallersMediaSections()
            }
            if let problem {
                Section { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            }
        }
        .task { await load() }
        .refreshable { await load() }
    }

    @ViewBuilder
    private func cell(_ item: MediaItem) -> some View {
        let label = VStack(spacing: 4) {
            MediaThumb(id: item.id).frame(height: 110)
            if !item.title.isEmpty {
                Text(item.title).font(AppFont.body).lineLimit(1).foregroundStyle(.primary)
            }
        }
        if let pick {
            Button {
                Task {
                    await MediaCache.shared.load(item.id)
                    if let data = MediaCache.shared.data[item.id] { pick(data); dismiss() }
                }
            } label: { label }
            .buttonStyle(.plain)
        } else {
            NavigationLink {
                MediaItemScreen(item: item, canEdit: canAdd(item.library)) { change in
                    var list = items[item.library] ?? []
                    if let change, let index = list.firstIndex(where: { $0.id == item.id }) { list[index] = change }
                    if change == nil { list.removeAll { $0.id == item.id } }
                    items[item.library] = list
                }
            } label: { label }
            .buttonStyle(.plain)
        }
    }

    /// The Sysop adds to System Media and Clip Art; everyone adds to their own My Media.
    private func canAdd(_ library: MediaLibrary) -> Bool { library == .user || session.isSysop }

    private func load() async {
        guard let key = session.myKey, let system = session.system else { loading = false; return }
        problem = nil
        do {
            for library in libraries {
                items[library] = try await Board.media(library, sysop: system.sysop, myKey: key)
            }
        } catch {
            problem = Board.explain(error)
        }
        loading = false
    }
}

/// Add from Photos or Files. Apple TV has neither, so it can only look.
private struct MediaAddButtons: View {
    let library: MediaLibrary
    let added: (MediaItem) -> Void
    @State private var working = false
    @State private var note: String?
    #if !os(tvOS)
    @State private var photo: PhotosPickerItem?
    @State private var pickingFile = false
    #endif

    var body: some View {
        #if os(tvOS)
        Text("Add pictures from Rep Crew Accountability on an iPhone, iPad or Mac.").font(AppFont.body).foregroundStyle(.secondary)
        #else
        PhotosPicker(selection: $photo, matching: .images) {
            Label("Add from Photos", systemImage: "photo.badge.plus").font(AppFont.bodyBold)
        }
        .disabled(working)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                photo = nil
                await add(data, title: "")
            }
        }
        Button { pickingFile = true } label: {
            Label("Add from Files", systemImage: "folder.badge.plus").font(AppFont.bodyBold)
        }
        .disabled(working)
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let open = url.startAccessingSecurityScopedResource()
            let data = try? Data(contentsOf: url)
            if open { url.stopAccessingSecurityScopedResource() }
            Task { await add(data, title: url.deletingPathExtension().lastPathComponent) }
        }
        if working { ProgressView() }
        if let note { Text(note).font(AppFont.body).foregroundStyle(.secondary) }
        #endif
    }

    private func add(_ picked: Data?, title: String) async {
        guard let picked, let data = BoardImages.prepared(picked) else {
            note = "That file isn't a picture Rep Crew Accountability can read."
            return
        }
        working = true
        note = nil
        do {
            let item = try await Board.addMedia(library, title: title, data: data)
            MediaCache.shared.put(item.id, data)
            added(item)
        } catch {
            note = Board.explain(error)
        }
        working = false
    }
}

/// One picture: big, with its title, who sees it, and Delete.
private struct MediaItemScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State var item: MediaItem
    let canEdit: Bool
    /// The changed item, or nil once it's deleted.
    let changed: (MediaItem?) -> Void
    @State private var working = false
    @State private var note: String?
    @State private var savedItem: MediaItem?

    var body: some View {
        MenuFrame(page: item.title.isEmpty ? item.library.label : item.title) {
            Section {
                MediaThumb(id: item.id).frame(maxWidth: .infinity, minHeight: 240, maxHeight: 420)
            }
            if canEdit {
                Section {
                    TextField("Title", text: $item.title).font(AppFont.body)
                    if item.library != .user {
                        RuleField(title: "Who sees it (empty = everyone)", rule: $item.rule)
                    }
                    AutosaveStatus(working: working, dirty: item != savedItem, ready: AccessRule.problem(item.rule) == nil,
                                   notReady: "Not saved: fix the rule marked in red.")
                    Button(role: .destructive) { Task { await delete() } } label: {
                        Text("Delete Picture").font(AppFont.bodyBold)
                    }
                    .disabled(working)
                } footer: {
                    Text(note ?? "Deleting it doesn't change a menu or slot already using it.").font(AppFont.body)
                }
            }
        }
        .onAppear { if savedItem == nil { savedItem = item } }
        .autosave($item, dirty: canEdit && savedItem != nil && item != savedItem, ready: AccessRule.problem(item.rule) == nil) { await save() }
    }

    private func save() async {
        working = true
        do {
            try await Board.updateMedia(item)
            changed(item)
            savedItem = item
        } catch {
            note = Board.explain(error)
        }
        working = false
    }

    private func delete() async {
        working = true
        do {
            try await Board.deleteMedia(item.id)
            changed(nil)
            dismiss()
        } catch {
            note = Board.explain(error)
        }
        working = false
    }
}
