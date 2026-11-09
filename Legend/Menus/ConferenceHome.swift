//
//  ConferenceHome.swift
//  Legend
//
//  A conference's home page: its banner and picture, in its own color and font, with what it's about and who's in it.
//  Users Menu → Conferences opens on a row of cards you swipe through — the board first, then each conference you're
//  in — and Find a Conference searches all of them.
//
//  REM: amber 281 (checklist #71, Rep Crew e97e449, ec6b9db). His word 2026-11-08: "groups are conferences" (ruling 191:
//  Legend's Conferences take Rep Crew's home pages, banners, invites and Find a Group). Rep Crew's words, 2026-10-29:
//  "yes they can be in multiple groups swipe right and left between your groups you are in" · "maybe the groups have
//  home pages with banners and an avatar" · fonts and colors.
//  REM: Legend wins where they differ ("legend bbs is the tie breaker"): the Sysop makes conferences and sets their look
//  (Rep Crew's crew leader did); membership stays the conference's rule. Rep Crew's group challenges aren't carried:
//  a Legend conference holds no challenges. Invites and Ask to Join are the second piece of 281.
//  REM: Swipe = a paging horizontal scroll, so it works the same on iPhone, iPad, Mac (trackpad) and Apple TV (focus).
//

import CoreGraphics
import PhotosUI
import SwiftUI

/// The Sysop's color choices. Each one carries white text.
enum ConferenceTheme: String, CaseIterable, Identifiable {
    case olive, ocean, sunset, berry, slate, forest
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var color: Color {
        switch self {
        case .olive: Color(red: 0.42, green: 0.56, blue: 0.14)
        case .ocean: Color(red: 0.05, green: 0.36, blue: 0.62)
        case .sunset: Color(red: 0.80, green: 0.33, blue: 0.10)
        case .berry: Color(red: 0.55, green: 0.12, blue: 0.40)
        case .slate: Color(red: 0.27, green: 0.31, blue: 0.36)
        case .forest: Color(red: 0.10, green: 0.40, blue: 0.20)
        }
    }
}

/// The Sysop's font choices. Only the style changes; sizes stay Legend's (AppFont, 18 pt and up, Dynamic Type).
enum ConferenceFont: String, CaseIterable, Identifiable {
    case standard, rounded, serif, monospaced
    var id: String { rawValue }
    var title: String { self == .monospaced ? "Typewriter" : rawValue.capitalized }
    var design: Font.Design {
        switch self {
        case .standard: .default
        case .rounded: .rounded
        case .serif: .serif
        case .monospaced: .monospaced
        }
    }
}

extension Conference {
    var themeChoice: ConferenceTheme { theme.flatMap(ConferenceTheme.init) ?? .olive }
    var fontChoice: ConferenceFont { font.flatMap(ConferenceFont.init) ?? .standard }
    var bannerRecord: String { "conf-banner-\(id.uuidString)" }
    var avatarRecord: String { "conf-avatar-\(id.uuidString)" }
}

/// Conference pictures, kept once seen so swiping doesn't refetch.
@MainActor
final class ConferencePictures: ObservableObject {
    static let shared = ConferencePictures()
    @Published private(set) var images: [String: CGImage] = [:]
    private var loaded: Set<String> = []

    func load(_ recordName: String, sysop: String, myKey: String, again: Bool = false) async {
        guard again || !loaded.contains(recordName) else { return }
        loaded.insert(recordName)
        let data = await Board.conferenceImage(recordName, sysop: sysop, myKey: myKey)
        images[recordName] = data.flatMap(BoardImages.cgImage)
    }

    func set(_ recordName: String, _ data: Data?) {
        loaded.insert(recordName)
        images[recordName] = data.flatMap(BoardImages.cgImage)
    }
}

// MARK: - The card

/// A conference's banner, picture and name, in its color and font.
struct ConferenceCard: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var pictures = ConferencePictures.shared
    let conference: Conference

    var body: some View {
        let theme = conference.themeChoice
        ZStack(alignment: .bottomLeading) {
            Group {
                if let banner = pictures.images[conference.bannerRecord] {
                    Image(decorative: banner, scale: 1).resizable().scaledToFill()
                } else {
                    theme.color
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
            HStack(spacing: 12) {
                ConferenceAvatar(conference: conference, size: 64)
                VStack(alignment: .leading, spacing: 2) {
                    Text(conference.name).font(AppFont.title.bold()).fontDesign(conference.fontChoice.design)
                        .foregroundStyle(.white).lineLimit(2)
                    if !conference.about.isEmpty {
                        Text(conference.about).font(AppFont.body).fontDesign(conference.fontChoice.design)
                            .foregroundStyle(.white.opacity(0.9)).lineLimit(1)
                    }
                }
            }
            .padding()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .task(id: conference.id) {
            guard let sysop = session.system?.sysop, let me = session.myKey else { return }
            await pictures.load(conference.bannerRecord, sysop: sysop, myKey: me)
            await pictures.load(conference.avatarRecord, sysop: sysop, myKey: me)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Round picture; the conference's icon when there's none.
struct ConferenceAvatar: View {
    @ObservedObject private var pictures = ConferencePictures.shared
    let conference: Conference
    let size: CGFloat

    var body: some View {
        Group {
            if let image = pictures.images[conference.avatarRecord] {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                Image(systemName: conference.icon).resizable().scaledToFit().padding(size * 0.22).foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .background(conference.themeChoice.color)
        .clipShape(Circle())
        .overlay(Circle().stroke(.white, lineWidth: 3))
        .accessibilityHidden(true)
    }
}

/// The board's own card, first in the row: everyone on the system.
/// REM: amber 282 / Rep Crew build 220: the board itself is the parent, never one of the conferences.
struct BoardCard: View {
    @EnvironmentObject private var session: Session

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "building.columns.fill").font(.system(size: 44)).foregroundStyle(.white).accessibilityHidden(true)
            Text(session.system?.name ?? System.starterName).font(AppFont.title.bold()).foregroundStyle(.white)
            Text("Everyone on the system").font(AppFont.body).foregroundStyle(.white.opacity(0.9))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ConferenceTheme.slate.color, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Swipe between your conferences

struct ConferencePager: View {
    let conferences: [Conference]

    var body: some View {
        Section {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    BoardCard().containerRelativeFrame(.horizontal)
                    ForEach(conferences) { conference in
                        NavigationLink { ConferenceScreen(conference: conference) } label: {
                            ConferenceCard(conference: conference)
                        }
                        .buttonStyle(.plain)
                        .containerRelativeFrame(.horizontal)
                        .accessibilityIdentifier("conferenceCard")
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .frame(height: 230)
            .listRowInsets(EdgeInsets())
        } header: {
            Text(conferences.isEmpty ? "Conferences" : "Your conferences: swipe").font(AppFont.bodyBold)
                .foregroundStyle(.primary).textCase(nil)
        }
    }
}

// MARK: - Find a Conference

struct FindConferencesScreen: View {
    @EnvironmentObject private var session: Session
    @State private var search = ""

    private var found: [Conference] {
        let all = session.system?.conferences ?? []
        let words = search.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return all }
        return all.filter { $0.name.localizedCaseInsensitiveContains(words) || $0.about.localizedCaseInsensitiveContains(words) }
    }

    var body: some View {
        MenuFrame(page: "Find a Conference") {
            Section {
                if found.isEmpty {
                    EmptyLine(search.isEmpty ? "No conferences yet." : "No conference matches.", icon: "magnifyingglass")
                }
                ForEach(found) { conference in
                    NavigationLink { ConferenceScreen(conference: conference) } label: {
                        HStack(spacing: 12) {
                            ConferenceAvatar(conference: conference, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(conference.name).font(AppFont.bodyBold).fontDesign(conference.fontChoice.design)
                                Text(session.passes(conference.rule) ? "You're in it" : "Not in it yet")
                                    .font(AppFont.body).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } footer: {
                Text("The Sysop sets who's in each one.").font(AppFont.body)
            }
        }
        .searchable(text: $search, prompt: "Conference name or what it's about")
    }
}

// MARK: - The Sysop sets the look

/// On the Conference Menu's page for one conference: color, font, banner and picture.
struct ConferenceLookSection: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var pictures = ConferencePictures.shared
    @Binding var conference: Conference
    @State private var working = false
    @State private var note: String?
    #if !os(tvOS)
    @State private var bannerPick: PhotosPickerItem?
    @State private var avatarPick: PhotosPickerItem?
    #endif

    var body: some View {
        Section {
            ConferenceCard(conference: conference).frame(height: 200).listRowInsets(EdgeInsets())
            Picker(selection: Binding(get: { conference.themeChoice }, set: { conference.theme = $0.rawValue })) {
                ForEach(ConferenceTheme.allCases) { Text($0.title).tag($0) }
            } label: { Text("Color").font(AppFont.body) }
            Picker(selection: Binding(get: { conference.fontChoice }, set: { conference.font = $0.rawValue })) {
                ForEach(ConferenceFont.allCases) { Text($0.title).tag($0) }
            } label: { Text("Font").font(AppFont.body) }
            pickers
            if working { ProgressView() }
            if let note { Text(note).font(AppFont.body).foregroundStyle(.secondary) }
        } header: {
            Text("Home page").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            Text("Pictures save right away. Color and font save with the Conference Menu.").font(AppFont.body)
        }
    }

    @ViewBuilder
    private var pickers: some View {
        #if os(tvOS)
        Text("Upload pictures from Legend on an iPhone, iPad or Mac.").font(AppFont.body).foregroundStyle(.secondary)
        #else
        PhotosPicker(selection: $bannerPick, matching: .images) {
            Label(pictures.images[conference.bannerRecord] == nil ? "Choose Banner" : "Change Banner",
                  systemImage: "rectangle.on.rectangle").font(AppFont.bodyBold)
        }
        .disabled(working)
        .onChange(of: bannerPick) { _, item in pick(item, conference.bannerRecord) { bannerPick = nil } }
        PhotosPicker(selection: $avatarPick, matching: .images) {
            Label(pictures.images[conference.avatarRecord] == nil ? "Choose Picture" : "Change Picture",
                  systemImage: "person.crop.circle").font(AppFont.bodyBold)
        }
        .disabled(working)
        .onChange(of: avatarPick) { _, item in pick(item, conference.avatarRecord) { avatarPick = nil } }
        // REM: no "…" menu (his word 11-05): each removal is its own button.
        if pictures.images[conference.bannerRecord] != nil {
            Button(role: .destructive) { Task { await save(nil, conference.bannerRecord) } } label: {
                Label("Remove Banner", systemImage: "trash").font(AppFont.body)
            }
            .disabled(working)
        }
        if pictures.images[conference.avatarRecord] != nil {
            Button(role: .destructive) { Task { await save(nil, conference.avatarRecord) } } label: {
                Label("Remove Picture", systemImage: "trash").font(AppFont.body)
            }
            .disabled(working)
        }
        #endif
    }

    #if !os(tvOS)
    private func pick(_ item: PhotosPickerItem?, _ recordName: String, clear: @escaping () -> Void) {
        guard let item else { return }
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            clear()
            guard let data, let ready = BoardImages.prepared(data) else {
                note = "That picture couldn't be used. Try another."
                return
            }
            await save(ready, recordName)
        }
    }
    #endif

    private func save(_ data: Data?, _ recordName: String) async {
        working = true
        note = nil
        do {
            try await Board.saveConferenceImage(recordName, data)
            pictures.set(recordName, data)
            note = data == nil ? "Removed." : "Saved. Everyone on the system sees it."
        } catch {
            note = Board.explain(error)
        }
        working = false
    }
}
