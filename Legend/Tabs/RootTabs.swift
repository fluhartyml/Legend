//
//  RootTabs.swift
//  Legend
//
//  The five tabs ARE the BBS's main menu. They stay on screen; the menus change in the frame above them.
//  REM: Hannah's suggestion via him, 2026-10-29 (tabs along the bottom), settled to five: Home, Leaderboard,
//  Feed, Chat, Profile (Chat renamed Comms, his word 2026-10-30). 2026-11-15: Feed folded into Home and Profile (his
//  hybrid), so FOUR: Home, Leaderboard, Comms, Profile. His rule: "tab bar can only have five tabs no more than five". His word, 2026-10-30: "it was meant to be the main menue page of the bbs and all sub
//  menues appear above the five tabs are persistant and menus change in the frame above". "build it".
//  REM: each tab keeps its own NavigationStack, so a menu opened in one tab is still there when you come back.

import SwiftUI

struct RootTabs: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var inbox = InboxStore.shared
    @Environment(\.scenePhase) private var scenePhase
    // REM: amber 165 / 170 (Rep Crew 218: "The user should be at their profile page profile tab with their banner"). Legend
    // REM: HIS RULING 2026-11-14, after mapping it out: "home should be the default then home is geared toards rep crew
    // REM: accountability and profile is geard more toards social networking". Home = today's reps, challenges and crew;
    // REM: Profile = your own view of your home page (the public page plus what only you see) and your timeline.
    // REM: Settings → Open On lets each person pick. (Profile was the default for one build, 213, earlier the same day.)
    // REM: HIS WORD 2026-11-28 ~18:00 (via Grok, build 272): "remember the last tab used" — first launch opens Home,
    // REM: after that the tab you were on, the way Apple's own apps reopen. Settings → Open On keeps Home or Profile
    // REM: for anyone who wants a fixed tab; "Last tab used" is the default.
    @AppStorage(RootTabs.startKey) private var startTab = RootTabs.lastUsed
    @AppStorage(RootTabs.lastKey) private var lastTab = "home"
    @State private var selection = ""
    static let startKey = "startTab"
    static let lastKey = "lastTab"
    static let lastUsed = "last"
    private var opening: String { startTab == RootTabs.lastUsed ? lastTab : startTab }

    var body: some View {
        TabView(selection: Binding(get: { selection.isEmpty ? opening : selection }, set: { selection = $0; lastTab = $0 })) {
            Tab("Home", systemImage: "house.fill", value: "home") {
                HomeRoot()
            }
            // REM: Amber 03.014: renamed Statistics; the stored value stays "leaderboard" so a remembered tab still opens.
            Tab("Statistics", systemImage: "chart.xyaxis.line", value: "leaderboard") {
                NavigationStack { LeaderboardTab().modifier(SearchButton()) }
            }
            #if os(tvOS)
            // REM: blueprint 7.2 (Q7): Rep Crew's Apple TV board — announcements, your week, then the boards (TVBoard.swift).
            // REM: Apple TV only, so the tab count stays within his five ("tab bar can only have five tabs no more than five").
            Tab("Board", systemImage: "sportscourt.fill", value: "tvBoard") {
                TVBoardView()
            }
            #endif
            // REM: NO FEED TAB — his hybrid 11-15: "removing a dedicated feed tab and adding four feeds to two bottom frames".
            // REM: Home's lower frame has Public and Following (FeedTab.swift → HomeFeeds); Profile's has Private and
            // REM: Public (ProfileTab.swift). (Earlier the same morning Feed got a newspaper icon, his "change the feed
            // REM: icon", after he tapped its speech bubbles expecting Comms.)
            Tab("Comms", systemImage: "envelope.fill", value: "comms") {
                NavigationStack { CommsTab().modifier(SearchButton()) }
            }
            #if !os(tvOS)
            .badge(inbox.unread)   // amber 274: Inbox items not seen yet
            #endif
            // REM: the badge counts "so and so is following you" notices not yet seen (his word, 2026-11-02).
            // tvOS has no tab badges; there the notice shows on the Profile tab itself.
            #if os(tvOS)
            Tab("Profile", systemImage: "person.crop.circle.fill", value: "profile") {
                NavigationStack { ProfileTab() }
            }
            #else
            Tab("Profile", systemImage: "person.crop.circle.fill", value: "profile") {
                NavigationStack { ProfileTab().modifier(SearchButton()) }
            }
            .badge(session.newFollowers.count)
            #endif
            // REM: amber 006 meant Search as the separate round button beside the floating bar — but on his iPhone
            // REM: (Legend 216 TestFlight, 11-14 22:17, "The dot dot dot tab needs to go") iOS counted it as a sixth tab and
            // REM: hid Comms and Profile behind "More". His "yes build it" 11-15: on iPhone/iPad Search is a magnifying
            // REM: glass at the top of every tab (SearchButton, SearchTab.swift), so the bar is exactly the five tabs.
            // REM: Mac and Apple TV have no five-tab limit and keep the Search tab.
            #if !os(iOS)
            Tab(value: "search", role: .search) {
                NavigationStack { SearchTab() }
            }
            #endif
        }
        .modifier(MustReadCover())   // amber 273
        #if !os(tvOS)
        .modifier(WidgetSyncer())   // A-233: the Home Screen widget, its + taps, and the challenge it opens (WidgetSync.swift)
        #endif
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await inbox.refresh(session)
            await SharedChallenges.subscribeAllCrews()   // amber 278, once per launch
        }
    }
}

/// The Home tab. Phones: one column, the menu with the feeds under it. Big screens: the menu in a side column and,
/// beside it, the feeds until you pick a row; the row's page then opens in that column.
/// REM: his Rep Crew TestFlight note, 2026-11-18 7:22 AM (Home as one narrow column): "If wastes screen real estate".
/// REM: his word 11-18 17:1x: "legend gets the fix so it comes back to rep crew accountability fixed". Same rule as
/// REM: CryoTunes 87: 700 pt wide or more (iPad, the open Duo, a wide Mac window), measured from the width, not size classes.
struct HomeRoot: View {
    @EnvironmentObject private var session: Session
    @State private var width: CGFloat = 0

    var body: some View {
        #if os(tvOS)
        NavigationStack { MainMenu().modifier(SearchButton()) }
        #else
        GeometryReader { geo in
            Group {
                if width >= 700 {
                    NavigationSplitView {
                        MainMenu(feedsBelow: false).modifier(SearchButton())
                            .navigationSplitViewColumnWidth(min: 340, ideal: 400, max: 480)
                    } detail: {
                        NavigationStack {
                            List { HomeFeeds() }
                                .inlineTitleOnPhone()
                                .refreshable { await session.loadFriends() }
                        }
                    }
                    .navigationSplitViewStyle(.balanced)
                } else {
                    NavigationStack { MainMenu().modifier(SearchButton()) }
                }
            }
            .onAppear { width = geo.size.width }
            .onChange(of: geo.size.width) { _, w in width = w }
        }
        #endif
    }
}
