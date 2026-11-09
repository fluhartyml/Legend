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

    var body: some View {
        TabView {
            Tab("Home", systemImage: "house.fill") {
                NavigationStack { MainMenu() }
            }
            Tab("Leaderboard", systemImage: "chart.bar.fill") {
                NavigationStack { LeaderboardTab() }
            }
            Tab("Feed", systemImage: "bubble.left.and.bubble.right.fill") {
                NavigationStack { FeedTab() }
            }
            Tab("Comms", systemImage: "envelope.fill") {
                NavigationStack { CommsTab() }
            }
            // REM: the badge counts "so and so is following you" notices not yet seen (his word, 2026-11-02).
            // tvOS has no tab badges; there the notice shows on the Profile tab itself.
            #if os(tvOS)
            Tab("Profile", systemImage: "person.crop.circle.fill") {
                NavigationStack { ProfileTab() }
            }
            #else
            Tab("Profile", systemImage: "person.crop.circle.fill") {
                NavigationStack { ProfileTab() }
            }
            .badge(session.newFollowers.count)
            #endif
            // REM: amber 006: the separate round button beside the floating bar (SearchTab.swift).
            Tab("Search", systemImage: "magnifyingglass", role: .search) {
                NavigationStack { SearchTab() }
            }
        }
    }
}
