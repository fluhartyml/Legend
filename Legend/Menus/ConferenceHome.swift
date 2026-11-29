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
//  (Rep Crew's crew leader did); membership stays the conference's rule.
//  REM: OVERTURNED 2026-11-27 by merge blueprint 1.2 (amber C-003, locked 2026-11-26): "a Legend conference holds no
//  REM: challenges" no longer holds. A group read from Rep Crew shows its leader and its challenges (RepCrewGroups.swift).
//  REM: Part 2: invites and Ask to Join, Legend's way. The Sysop's invite or yes puts the person on the conference's
//  REM: invited list, so they're in at once (Legend has no accept step: pass the rule or be let in, you're in), and a
//  REM: message tells them. Asking is a SysopMail of kind "join" (Board.askToJoin). To leave a conference they were let
//  REM: into, they ask the Sysop (Contact the Sysop), as with every other Sysop setting.
//  REM: Swipe = a paging horizontal scroll, so it works the same on iPhone, iPad, Mac (trackpad) and Apple TV (focus).
//
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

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
    // Blueprint 1.1: a Rep Crew group's pictures are its leader's CrewPhotos (read in RepCrewGroups.photo).
    var bannerRecord: String { repCrewGroupID.map { "groupbanner.\($0)" } ?? "conf-banner-\(id.uuidString)" }
    var avatarRecord: String { repCrewGroupID.map { "groupavatar.\($0)" } ?? "conf-avatar-\(id.uuidString)" }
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
        let data = recordName.hasPrefix("groupbanner.") || recordName.hasPrefix("groupavatar.")
            ? await RepCrewGroups.shared.photo(recordName)
            : await Board.conferenceImage(recordName, sysop: sysop, myKey: myKey)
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

// MARK: - Swipe between your conferences

/// Each conference you're in, one card per page. Tap a card for its home page.
//  REM: amber 282 (checklist #72, Rep Crew 98ddd47 / build 220). His word, 2026-11-02: "we need to define The Smitty
//  REM: Bunch as a Parent container of all groups. there fore it 'the Smitty Bunch' should never be refered to or listed
//  REM: as a group". His word 2026-11-06: The Smitty Bunch is "the working name of the 'BBS'". In Legend that's the board
//  REM: itself: it's the app's title and holds every conference, so it never gets a card in this row.
struct ConferencePager: View {
    let conferences: [Conference]

    var body: some View {
        if !conferences.isEmpty {
            Section {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 12) {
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
                .scrollIndicators(conferences.count > 1 ? .automatic : .hidden)
                .frame(height: 230)
                .listRowInsets(EdgeInsets())
            } header: {
                Text(conferences.count > 1 ? "Your groups: swipe" : "Your group").font(AppFont.bodyBold)
                    .foregroundStyle(.primary).textCase(nil)
            }
        }
    }
}

// MARK: - Find a Conference

struct FindConferencesScreen: View {
    @EnvironmentObject private var session: Session
    @State private var search = ""

    private var found: [Conference] {
        let all = session.allGroups
        let words = search.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return all }
        return all.filter { $0.name.localizedCaseInsensitiveContains(words) || $0.about.localizedCaseInsensitiveContains(words) }
    }

    var body: some View {
        MenuFrame(page: "Find a Group") {
            if search.isEmpty { SuggestedGroupsSection() }   // Blueprint 5.5: the matchmaking door
            Section {
                if found.isEmpty {
                    EmptyLine(search.isEmpty ? "No groups yet." : "No group matches.", icon: "magnifyingglass")
                }
                ForEach(found) { conference in
                    NavigationLink { ConferenceScreen(conference: conference) } label: {
                        HStack(spacing: 12) {
                            ConferenceAvatar(conference: conference, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(conference.name).font(AppFont.bodyBold).fontDesign(conference.fontChoice.design)
                                Text(session.isIn(conference) ? "You're in it" : "Not in it yet")
                                    .font(AppFont.body).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } footer: {
                Text("Open a group to join it.").font(AppFont.body)
            }
        }
        .searchable(text: $search, prompt: "Group name or what it's about")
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
                .accessibilityIdentifier("conferenceCardPreview")
            // REM: amber 302 (Rep Crew b8c927d, his feedback on Rep Crew 221: "They need to show samples beforet they get
            // REM: replaced by the creator"). The card above is live: its color and icon stand in until pictures are chosen,
            // REM: and a saved picture shows at once (ConferencePictures.set). This line says the stand-in is a sample.
            // REM: Rep Crew's "swipe down keeps your work" has nothing to fix here: this is a pushed page that autosaves.
            if pictures.images[conference.bannerRecord] == nil || pictures.images[conference.avatarRecord] == nil {
                Text("This is a sample. Choose a banner and a picture to replace it.").font(AppFont.body)
            }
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
            Text("Pictures save right away. Color and font save with Group Setup.").font(AppFont.body)
        }
    }

    @ViewBuilder
    private var pickers: some View {
        #if os(tvOS)
        Text("Upload pictures from Rep Crew Accountability on an iPhone, iPad or Mac.").font(AppFont.body).foregroundStyle(.secondary)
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
            note = data == nil ? "Removed." : "Saved. Everyone on \(Client.place) sees it."
        } catch {
            note = Board.explain(error)
        }
        working = false
    }
}

// MARK: - Invites and Ask to Join (amber 281 part 2)

extension Session {
    /// In a group: you tapped Join (or asked and were let in), and its rule or an invite allows you. You're always in a
    /// group you started. REM: Legend 202, his word 2026-11-13: "they should not be automatically entered in the group
    /// without their asking to be in it first" (B-101.4: an invite is never a membership). See MemberGroups.swift.
    func isIn(_ conference: Conference) -> Bool {
        // Blueprint 1.1: a Rep Crew group's members are its Rep Crew Memberships.
        if let groupID = conference.repCrewGroupID { return RepCrewGroups.shared.mine.contains(groupID) }
        guard let me = myKey else { return false }
        let groups = MemberGroups.shared
        if groups.moderator(of: conference.id) == me { return true }
        // REM: his word 2026-11-28 17:4x: "not of every group, of the group i make or join" — the maker is in it, so Home
        // REM: never says "You're not in a group yet" to the person who just made one. Same fallback as the roster
        // REM: (Conferences.swift): a group from before `creator` was kept belongs to the head coach who made it.
        if (conference.creator ?? system?.sysop) == me { return true }
        return canJoin(conference) && groups.hasJoined(conference.id, me)
    }
}

/// On a conference you're not in: ask the Sysop to let you in.
struct AskToJoinConference: View {
    @EnvironmentObject private var session: Session
    let conference: Conference
    @State private var asked = false
    @State private var loaded = false
    @State private var working = false
    @State private var note: String?

    var body: some View {
        Section {
            Text("You're not in this one yet.").font(AppFont.body)
            if asked {
                Text("You asked to join. The head coach will answer.").font(AppFont.body).foregroundStyle(.secondary)
            } else if loaded {
                Button { Task { await ask() } } label: {
                    Label("Ask to Join", systemImage: "hand.raised.fill").font(AppFont.bodyBold)
                }
                .disabled(working)
                .accessibilityIdentifier("askToJoinConference")
            }
            if let note { Text(note).font(AppFont.body).foregroundStyle(.red) }
        }
        .task {
            if let me = session.myKey, let all = try? await Board.conferenceRequests(myKey: me) {
                asked = all.contains { $0.fromKey == me && $0.conferenceID == conference.id.uuidString }
            }
            loaded = true
        }
    }

    private func ask() async {
        working = true
        note = nil
        do {
            try await Board.askToJoin(conference.id, handle: session.me?.handle ?? "")
            asked = true
        } catch {
            note = Board.explain(error)
        }
        working = false
    }
}

/// The Sysop's side, on the Conference Menu: requests waiting, Invite People, and who was let in.
/// Changes here save with the Conference Menu, like the rest of the conference.
struct ConferenceInvites: View {
    @EnvironmentObject private var session: Session
    @Binding var conference: Conference
    let roster: BoardRoster?
    @State private var requests: [Board.ConferenceRequest] = []
    @State private var declined = ConferenceInvites.declinedIDs
    private static let declinedKey = "legend-conference-declined"

    private var invited: [String] { conference.invited ?? [] }

    /// Requests for this conference from people not in it, not yet turned down. One per person.
    private var waiting: [Board.ConferenceRequest] {
        var seen = Set<String>()
        let byRule = Set(roster?.members(conference.rule).map(\.id) ?? [])
        return requests.filter { request in
            request.conferenceID == conference.id.uuidString && !declined.contains(request.id)
                && !invited.contains(request.fromKey) && !byRule.contains(request.fromKey)
                && seen.insert(request.fromKey).inserted
        }
    }

    var body: some View {
        Section {
            ForEach(waiting) { request in
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(name(request.fromKey, fallback: request.handle)) asked to join.").font(AppFont.body)
                    Button { letIn(request.fromKey) } label: {
                        Label("Let Them In", systemImage: "checkmark").font(AppFont.bodyBold)
                    }
                    .buttonStyle(.borderless)
                    Button(role: .destructive) { decline(request) } label: {
                        Label("Decline", systemImage: "xmark").font(AppFont.bodyBold)
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.vertical, 4)
            }
            NavigationLink { InvitePeopleScreen(conference: $conference, roster: roster) } label: {
                Label("Invite People", systemImage: "person.badge.plus").font(AppFont.bodyBold)
            }
            .accessibilityIdentifier("invitePeople")
            ForEach(invited, id: \.self) { key in
                HStack {
                    Text(name(key, fallback: "Someone")).font(AppFont.body)
                    Spacer()
                    Button(role: .destructive) { conference.invited = invited.filter { $0 != key } } label: {
                        Label("Remove", systemImage: "person.badge.minus").font(AppFont.body)
                    }
                    .buttonStyle(.borderless)
                }
            }
        } header: {
            Text("Invites and requests").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            Text("Anyone you invite or let in may join whatever the rule says. An invite is a letter: they tap Join to be in it.").font(AppFont.body)
        }
        .task {
            if let me = session.myKey { requests = (try? await Board.conferenceRequests(myKey: me)) ?? [] }
        }
    }

    private func name(_ key: String, fallback: String) -> String {
        roster?.people.first { $0.id == key }?.caller.handle ?? (fallback.isEmpty ? "Someone" : fallback)
    }

    private func letIn(_ key: String) {
        guard !invited.contains(key) else { return }
        conference.invited = invited + [key]
        // REM: they asked, so letting them in puts them in (their request counts as their Join).
        ConferenceInvites.tell(key, conference: conference.name, session: session)
    }

    private func decline(_ request: Board.ConferenceRequest) {
        declined.insert(request.id)
        UserDefaults.standard.set(declined.sorted().joined(separator: "\n"), forKey: Self.declinedKey)
    }

    private static var declinedIDs: Set<String> {
        Set((UserDefaults.standard.string(forKey: declinedKey) ?? "").split(separator: "\n").map(String.init))
    }

    /// An invite letter: they decide whether to join (B-101.4: opt-in only).
    @MainActor static func invite(_ key: String, conference: String, session: Session) {
        guard let me = session.myKey else { return }
        Task { _ = await MessageCenter().send("You're invited to join \(conference). Open Groups, then Find a Group, and tap Join if you'd like to.", to: key, myKey: me) }
    }

    /// A sealed message from the Sysop (Messages, amber 100 / 275), so it lands in their Inbox with a notification.
    @MainActor static func tell(_ key: String, conference: String, session: Session) {
        guard let me = session.myKey else { return }
        Task { _ = await MessageCenter().send("You're in \(conference) now. Find it under Groups.", to: key, myKey: me) }
    }
}

/// Everyone on the board who isn't in the conference yet; tap to invite.
private struct InvitePeopleScreen: View {
    @EnvironmentObject private var session: Session
    @Binding var conference: Conference
    let roster: BoardRoster?
    @State private var search = ""

    private var candidates: [BoardRoster.Person] {
        guard let roster else { return [] }
        let inIt = Set(roster.members(of: conference).map(\.id))
        let words = search.trimmingCharacters(in: .whitespaces)
        return roster.people.filter { !inIt.contains($0.id) && $0.id != session.myKey }
            .filter { words.isEmpty || $0.caller.handle.localizedCaseInsensitiveContains(words) }
    }

    var body: some View {
        MenuFrame(page: "Invite People") {
            Section {
                if roster == nil { ProgressView() }
                if roster != nil && candidates.isEmpty { EmptyLine("Everyone is in it already.", icon: "person.3") }
                ForEach(candidates) { person in
                    Button {
                        conference.invited = (conference.invited ?? []) + [person.id]
                        ConferenceInvites.invite(person.id, conference: conference.name, session: session)
                    } label: {
                        Label("Invite \(person.caller.handle)", systemImage: "person.badge.plus").font(AppFont.body)
                    }
                }
            } footer: {
                Text("Saves with Group Setup.").font(AppFont.body)
            }
        }
        .searchable(text: $search, prompt: "Crew member name")
    }
}
