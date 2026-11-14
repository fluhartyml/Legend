//
//  RootTabs.swift
//  Legend
//
//  The five tabs ARE the BBS's main menu. They stay on screen; the menus change in the frame above them.
//  REM: Hannah's suggestion via him, 2026-10-29 (tabs along the bottom), settled to five: Home, Leaderboard,
//  Feed, Chat, Profile (Chat renamed Comms, his word 2026-10-30). His word, 2026-10-30: "it was meant to be the main menue page of the bbs and all sub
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
    @AppStorage(RootTabs.startKey) private var startTab = "home"
    @State private var selection = ""
    static let startKey = "startTab"

    var body: some View {
        TabView(selection: Binding(get: { selection.isEmpty ? startTab : selection }, set: { selection = $0 })) {
            Tab("Home", systemImage: "house.fill", value: "home") {
                NavigationStack { MainMenu() }
            }
            Tab("Leaderboard", systemImage: "chart.bar.fill", value: "leaderboard") {
                NavigationStack { LeaderboardTab() }
            }
            Tab("Feed", systemImage: "bubble.left.and.bubble.right.fill", value: "feed") {
                NavigationStack { FeedTab() }
            }
            Tab("Comms", systemImage: "envelope.fill", value: "comms") {
                NavigationStack { CommsTab() }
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
                NavigationStack { ProfileTab() }
            }
            .badge(session.newFollowers.count)
            #endif
            // REM: amber 006: the separate round button beside the floating bar (SearchTab.swift).
            Tab(value: "search", role: .search) {
                NavigationStack { SearchTab() }
            }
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
