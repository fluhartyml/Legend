//
//  LogonGate.swift
//  Legend
//
//  Shows the step of the logon sequence you're on; once you're in, the five tabs.

import SwiftUI

struct LogonGate: View {
    @StateObject private var session = Session()
    @ObservedObject private var systemName = SystemName.shared
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(UserAgreement.storageKey) private var agreedVersion = 0
    #if os(iOS)
    @AppStorage(PermissionSetup.doneKey) private var permissionSetupDone = false
    #endif

    var body: some View {
        Group {
            switch session.stage {
            case .connecting:
                VStack(spacing: 16) {
                    ProgressView()
                    // REM: "connect", never "call" — nothing dials (his word 2026-10-31).
                    Text("Connecting to \(systemName.name)…").font(AppFont.body)
                }
            case .shuttle:
                // REM: his word, 2026-11-02: "bring EULA over". Read and agreed before the Shuttle, once per version.
                if agreedVersion < UserAgreement.version { UserAgreementView() }
                // REM: GV-102/109: the Rep Crew client stays signed in like a bank app that keeps you logged in: once you've
                // REM: signed in with Apple, a fresh launch goes straight in, no Shuttle. Logoff still brings the Shuttle back.
                else if Client.staysSignedIn && session.hasSignIn {
                    VStack(spacing: 16) {
                        ProgressView()
                        Text("Connecting to \(systemName.name)…").font(AppFont.body)
                    }
                    // REM: 2026-11-11 his 16e showed "Operation … was cancelled": enterBoard() sets .connecting, which swaps
                    // REM: this view out and cancelled its own .task mid-CloudKit. So it starts unattached, once.
                    .onAppear { session.enterBoardOnce() }
                }
                else { ShuttleLogon() }
            case .application:
                NewUserApplication()
            case .onBoard:
                #if os(iOS)
                // REM: amber 207, his yes 2026-11-06: say why before Apple asks — once, before the logon sequence.
                if !permissionSetupDone { PermissionSetupView() }
                else if session.logonDue { LogonSequenceView() } else { RootTabs() }
                #else
                if session.logonDue { LogonSequenceView() } else { RootTabs() }
                #endif
            case .banned(let bans):
                NavigationStack { BannedScreen(bans: bans) }
            case .trouble(let message):
                VStack(spacing: 20) {
                    Text(message).font(AppFont.body).multilineTextAlignment(.center)
                    Button("Try Again") { Task { await session.enterBoard() } }
                        .font(AppFont.bodyBold)
                    Button("Back to Sign In") { session.logoff() }
                        .font(AppFont.body)
                }
                .padding(24)
            }
        }
        .environmentObject(session)
        .task { await session.start() }
        // REM: coming back from the background is the same call (his "not if the app goes to the background"); this only
        // catches a fresh launch whose board finished loading after the app became active.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { session.checkLogon(); session.touchPresence() }
            if phase == .background { session.leavePresence() }
        }
        // REM: Online Now's heartbeat: while Legend is open on the board, say so every 2 minutes.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(120))
                if scenePhase == .active { session.touchPresence() }
            }
        }
    }
}
