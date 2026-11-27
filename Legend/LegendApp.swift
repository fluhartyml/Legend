//
//  LegendApp.swift
//  Legend
//
//  Legend is the sandbox where Rep Crew is rebuilt from scratch on the Renegade BBS menu model.
//  REM: his words, 2026-10-30: "lets put this current version on the back burner and start from scratch" ·
//  "a swift file for every screen in the app meaning every menu and every profile".
//  The plan is Workshop/Rep-Crew-Menu-Tree-DRAFT-2026-10-30.html in the apartment.

import SwiftUI

@main
struct LegendApp: App {
    // REM: amber 271: Reply / Reply All from a crew message's notification (CrewMessages.swift).
    init() {
        CrewReplies.shared.install()
        #if !os(tvOS)
        WidgetSync.listen()   // REM: A-233: + taps on the Home Screen widget (WidgetSync.swift)
        #endif
        #if os(iOS)
        WatchBridge.shared.start()   // REM: A-236: sets from the Watch app, and today's goals to it (WatchBridge.swift)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            // REM: the logon sequence comes first (Shuttle, then the Application for new callers), then the five tabs.
            // His word, 2026-10-30: "lets get legend working on its own". Welcome screens aren't built yet.
            // REM: amber 211: challenges live in your private iCloud (ChallengeModels.swift). Blueprint 0.8b: if the
            // store won't open, ChallengeStoreGate shows a Try Again screen instead of the app crashing.
            ChallengeStoreGate {
                LogonGate()
                    #if !os(tvOS)
                    // REM: A-233: a tap on the widget opens its challenge once the tabs are up (WidgetSync.swift).
                    .onOpenURL { WidgetLink.shared.open($0) }
                    #endif
            }
        }
        #if os(macOS)
        // REM: the Mac window opened short enough to crush the Shuttle's hero (his screen, build 29).
        .defaultSize(width: 760, height: 1000)
        #endif
    }
}
