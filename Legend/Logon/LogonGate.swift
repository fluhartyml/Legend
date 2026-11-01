//
//  LogonGate.swift
//  Legend
//
//  Shows the step of the logon sequence you're on; once you're in, the five tabs.

import SwiftUI

struct LogonGate: View {
    @StateObject private var session = Session()
    @ObservedObject private var systemName = SystemName.shared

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
                ShuttleLogon()
            case .application:
                NewUserApplication()
            case .onBoard:
                RootTabs()
            case .banned(let bans):
                NavigationStack { BannedScreen(bans: bans) }
            case .trouble(let message):
                VStack(spacing: 20) {
                    Text(message).font(AppFont.body).multilineTextAlignment(.center)
                    Button("Try Again") { Task { await session.start() } }
                        .font(AppFont.bodyBold)
                    Button("Back to Logon") { session.logoff() }
                        .font(AppFont.body)
                }
                .padding(24)
            }
        }
        .environmentObject(session)
        .task { await session.start() }
    }
}
