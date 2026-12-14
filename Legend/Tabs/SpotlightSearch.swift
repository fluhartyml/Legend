//
//  SpotlightSearch.swift
//  Legend
//
//  The magnifying glass: one search box that reaches everything, so you skip the tabs and menus. Type, and results show
//  in groups — Do (actions), Go (screens and every menu command you're allowed), People, Challenges, Posts. Tap one and
//  you're there.
//
//  REM: HIS WORDS, 2026-11-15: "can the magnefying glass supercede the tabs and work like command space where you can
//  REM: bipass menue and reveals and just spotlight what ever you want to find or do?" · "i am just speaking
//  REM: metephorically with command space … make our magnefying glass operate inspired by command spacebar" — no
//  REM: keyboard shortcut is taken. "we are coding now but dont send to testflight till everything is coded".
//  REM: iPhone/iPad: the magnifying glass at the top of every tab opens it over the screen (SearchButton). Mac and Apple
//  REM: TV: it is the Search tab (SearchTab.swift).
//  REM: Only what you may open shows: menu commands pass the same rule the menus use (menuShows), Live Chat and Community
//  REM: Notes their commands, blocked people stay hidden, posts only from feeds you may read.
//

import SwiftData
import SwiftUI

struct SpotlightSearch: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    /// True when it opened over a screen (iPhone/iPad), so it has a Done button.
    var overScreen = false
    @State private var query = ""
    @FocusState private var focused: Bool
    @State private var callers: [Caller] = []
    @State private var posts: [Board.Post] = []
    @State private var loaded = false
    @Query(sort: \Challenge.startDate, order: .reverse) private var challenges: [Challenge]
    #if !os(tvOS)
    @State private var composing = false
    @State private var creating = false
    #endif

    // MARK: What it can reach

    private enum Group: String, CaseIterable { case `do` = "Do", go = "Go", people = "People", challenges = "Challenges", posts = "Posts" }

    private struct Item: Identifiable {
        let id: String
        let group: Group
        let title: String
        var subtitle = ""
        let icon: String
        /// Extra words that find it ("profile picture" finds Settings…).
        var words = ""
        var open: (() -> AnyView)? = nil
        var act: (() -> Void)? = nil
    }

    private func link(_ id: String, _ title: String, _ icon: String, words: String = "", _ view: @escaping () -> some View) -> Item {
        Item(id: id, group: .go, title: title, icon: icon, words: words, open: { AnyView(view()) })
    }

    private var actions: [Item] {
        var out: [Item] = []
        #if !os(tvOS)
        out.append(Item(id: "do.post", group: .do, title: "New Post", icon: "square.and.pencil", words: "write share picture photo",
                        act: { composing = true }))
        out.append(Item(id: "do.challenge", group: .do, title: "New Challenge", icon: "plus.circle.fill", words: "start create reps",
                        act: { creating = true }))
        #endif
        #if os(iOS)
        if HealthSets.available {
            out.append(Item(id: "do.weight", group: .do, title: "Log Weight", icon: "scalemass.fill", words: "weigh in scale health",
                            open: { AnyView(LogWeightScreen()) }))
        }
        #endif
        out.append(Item(id: "do.message", group: .do, title: "Send a Message", icon: "envelope.fill", words: "mail write comms",
                        open: { AnyView(MessagesScreen()) }))
        out.append(Item(id: "do.logoff", group: .do, title: "Sign Out", icon: "rectangle.portrait.and.arrow.right", words: "sign out log out quit",
                        act: { dismiss(); session.logoff() }))
        return out
    }

    private var screens: [Item] {
        var out: [Item] = [
            link("go.profile", "Your Profile", "person.crop.circle.fill", words: "me my page feed private public") { ProfileTab() },
            link("go.leaderboard", "Statistics", "chart.xyaxis.line", words: "statistics stats progress streak points scores leaderboard") { LeaderboardTab() },
            link("go.comms", "Comms", "envelope.fill", words: "communications chat mail") { CommsTab() },
            link("go.inbox", "Inbox", "tray.full.fill", words: "replies announcements requests") { InboxScreen() },
            link("go.messages", "Messages", "bubble.left.and.bubble.right.fill", words: "mail email") { MessagesScreen() },
            link("go.facetime", "Crew Contacts", "person.crop.circle.badge.checkmark", words: "call video facetime message contacts") { FaceTimeDirectory() },
            link("go.challenges", "Challenges", "figure.strengthtraining.traditional", words: "reps workouts join") { ChallengesScreen() },
            link("go.groups", "Find a Group", "person.3.fill", words: "groups conferences") { ConferencesScreen() },
            link("go.stats", "Your Stats", "chart.line.uptrend.xyaxis", words: "level points") { YourStats() },
            link("go.zip", "ZIP Code", "mappin.circle.fill", words: "location") { ZipCodeScreen() },
            link("go.settings", "Settings", "gearshape", words: "preferences options open on reminders") { CallerSettings() },
            link("go.about", "About", "info.circle", words: "version build help") { AboutLegend() },
        ]
        if session.can(.writeNotes) {
            out.append(link("go.notes", "Community Notes Requested", "flag.fill", words: "notes moderate") { NotesRequested() })
        }
        // Every menu command you may open, from every menu, as the menus show them.
        let menus = session.system?.menus ?? MenusConfig()
        var seen = Set(out.map(\.title))
        for menu in MenuID.shown {
            for entry in menus.config(menu).arranged(menu.items) where menuShows(entry, in: menu, session: session) {
                guard let destination = entry.spec.destination, !seen.contains(entry.title) else { continue }
                seen.insert(entry.title)
                out.append(Item(id: "menu.\(menu.rawValue).\(entry.spec.key)", group: .go, title: entry.title,
                                subtitle: menus.title(menu), icon: entry.icon, words: entry.spec.title, open: destination))
            }
        }
        return out
    }

    private var people: [Item] {
        callers.filter { !session.hidden.contains($0.id) }.map { caller in
            Item(id: "who.\(caller.id)", group: .people, title: caller.handle, subtitle: session.realName(of: caller),
                 icon: "person.crop.circle", open: { AnyView(UserCard(caller: caller)) })
        }
    }

    private var challengeItems: [Item] {
        challenges.map { challenge in
            Item(id: "ch.\(challenge.persistentModelID.hashValue)", group: .challenges, title: challenge.title,
                 subtitle: challenge.isActive ? "Running" : "", icon: "figure.strengthtraining.traditional",
                 open: { AnyView(ChallengeDetail(challenge: challenge)) })
        }
    }

    private var postItems: [Item] {
        let byKey = Dictionary(callers.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return posts.compactMap { post in
            guard !post.text.isEmpty, let author = byKey[post.author] else { return nil }
            return Item(id: "post.\(post.id)", group: .posts, title: String(post.text.prefix(120)),
                        subtitle: author.handle, icon: "text.bubble", open: { AnyView(UserCard(caller: author)) })
        }
    }

    // MARK: Matching

    private func score(_ item: Item, _ text: String) -> Int? {
        let title = item.title.lowercased()
        if title.hasPrefix(text) { return 0 }
        if title.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0.hasPrefix(text) }) { return 1 }
        if title.contains(text) { return 2 }
        if item.subtitle.lowercased().contains(text) || item.words.lowercased().contains(text) { return 3 }
        return nil
    }

    private var results: [(Group, [Item])] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        // Nothing typed yet: the things you can do, like Spotlight's suggestions.
        guard !text.isEmpty else { return [(.do, actions)] }
        let pools: [(Group, [Item], Int)] = [(.do, actions, 6), (.go, screens, 12), (.people, people, 8),
                                            (.challenges, challengeItems, 6), (.posts, postItems, 8)]
        var out: [(Group, [Item])] = []
        for (group, items, cap) in pools {
            let hits = ranked(items, text).prefix(cap)
            if !hits.isEmpty { out.append((group, Array(hits))) }
        }
        return out
    }

    /// Best match first; equal matches A to Z.
    private func ranked(_ items: [Item], _ text: String) -> [Item] {
        var scored: [(item: Item, score: Int)] = []
        for item in items {
            if let s = score(item, text) { scored.append((item, s)) }
        }
        scored.sort { a, b in
            if a.score != b.score { return a.score < b.score }
            return a.item.title.localizedCompare(b.item.title) == .orderedAscending
        }
        return scored.map(\.item)
    }

    // MARK: The screen

    var body: some View {
        List {
            let found = results
            if found.isEmpty {
                Label("Nothing matches “\(query)”.", systemImage: "magnifyingglass").font(AppFont.body).foregroundStyle(.secondary)
            }
            ForEach(found, id: \.0) { group, items in
                Section {
                    ForEach(items) { item in row(item) }
                } header: {
                    Text(group.rawValue).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                }
            }
        }
        .navigationTitle("Search")
        // REM: Amber 03.018 (LOCKED), Michael Dec 13: "This is the magnifying glass". Search keeps finding and doing; the placeholder is Apple's plain "Search", which no longer cuts off.
        .searchable(text: $query, prompt: "Search")
        #if !os(tvOS)
        .searchFocused($focused)   // the keyboard is up the moment it opens, like Spotlight
        #endif
        .toolbar {
            if overScreen {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .task {
            focused = true
            if !loaded { await load() }
        }
        #if !os(tvOS)
        .sheet(isPresented: $composing) { ComposePost {} }
        .sheet(isPresented: $creating) { NewChallenge() }
        #endif
    }

    @ViewBuilder private func row(_ item: Item) -> some View {
        let label = HStack(spacing: 12) {
            Image(systemName: item.icon).font(AppFont.body).foregroundStyle(.tint).frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(AppFont.bodyBold).lineLimit(2)
                if !item.subtitle.isEmpty { Text(item.subtitle).font(AppFont.body).foregroundStyle(.secondary).lineLimit(1) }
            }
        }
        if let open = item.open {
            NavigationLink { open() } label: { label }
        } else if let act = item.act {
            Button(action: act) { label }.foregroundStyle(.primary)
        }
    }

    /// People and posts come from the board; everything else is already on this device.
    private func load() async {
        guard let myKey = session.myKey else { return }
        if let all = try? await Board.allCallers() {
            callers = all.sorted { $0.handle.localizedCompare($1.handle) == .orderedAscending }
            let readable = all.filter { session.canSeeFeed(of: $0) && !session.hidden.contains($0.id) }.map(\.id)
            posts = (try? await Board.posts(byAny: readable, myKey: myKey)) ?? []
        }
        loaded = true
    }
}

/// iPhone/iPad: the magnifying glass at the top of each tab; it opens Spotlight search over the screen.
/// Elsewhere it adds nothing — Mac and Apple TV have the Search tab.
struct SearchButton: ViewModifier {
    @State private var open = false

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { open = true } label: { Label("Search", systemImage: "magnifyingglass") }
                        .accessibilityIdentifier("spotlight")
                }
            }
            .sheet(isPresented: $open) {
                NavigationStack { SpotlightSearch(overScreen: true) }
            }
        #else
        content
        #endif
    }
}
