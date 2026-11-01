//
//  ShuttleLogon.swift
//  Legend
//
//  The Shuttle Logon Menu (Renegade's ShuttleLogonMenu): the door before you're in. Sign in with Apple does both
//  of Renegade's choices at once, O1 "sign in" for a known caller and O2 "new user" for everyone else.
//  REM: his word, 2026-10-30: Sign in with Apple must ask for an email address, Share My Email or Hide My Email,
//  "but an email address".

import AuthenticationServices
import SwiftUI

struct ShuttleLogon: View {
    @EnvironmentObject private var session: Session
    @Environment(\.colorScheme) private var colorScheme
    @State private var problem: String?
    @State private var contacting = false
    @State private var otherBoards = false
    @ObservedObject private var systemName = SystemName.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            // REM: his word, 2026-10-31: the Legend logo sits to the left of the board name, build line and page name.
            HStack(alignment: .center, spacing: 16) {
                // REM: the Sysop's logo (System Info → Logo); his crown until the Sysop picks one.
                BoardImageView(slot: .logo)
                    .frame(width: 96, height: 96)
                VStack(alignment: .leading, spacing: 2) {
                    Text(systemName.name).font(AppFont.title)
                    BuildLine()
                    Text("Shuttle Logon").font(AppFont.heading).foregroundStyle(.secondary)
                }
            }
            // REM: the board's hero (System Info → Hero Image); the shuttle cockpit until the Sysop picks one.
            HeroView()
            // REM: "connect" and "users", never "call" or "callers" — nothing dials. His word 2026-10-31: "callers" was "a tad bit deceitful."
            // REM: the Sysop writes this line in System Info → Shuttle Message.
            Text(systemName.shuttleText)
                .font(AppFont.body)
                // REM: his feedback, build 44 on the iPhone 11 Pro: "Login text is truncated." The hero's layoutPriority
                // squeezed this line to one row. The message keeps its full height; the hero (min 220) gives way.
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            if let problem {
                Text(problem).font(AppFont.body).foregroundStyle(.red)
            }
            SignInWithAppleButton(.signIn) { request in
                request.requestedScopes = [.email]
            } onCompletion: { result in
                switch result {
                case .success(let authorization):
                    guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else { return }
                    problem = nil
                    Task { await session.signedIn(credential) }
                case .failure(let error):
                    // REM: tapping Cancel on Apple's sheet isn't a problem worth a red line.
                    if (error as? ASAuthorizationError)?.code != .canceled {
                        problem = error.localizedDescription
                    }
                }
            }
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .frame(height: 56)
            // REM: his word, 2026-10-30: the Shuttle needs a way to reach the Sysop, for someone banned or locked out.
            Button { contacting = true } label: {
                Label("Contact the Sysop", systemImage: "envelope.fill").font(AppFont.bodyBold)
            }
            .frame(maxWidth: .infinity)
            // REM: his word, 2026-11-01: the board switcher goes on the Shuttle ("build the hand-off switcher").
            Button { otherBoards = true } label: {
                Label("Other Systems", systemImage: "rectangle.stack.fill").font(AppFont.bodyBold)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(24)
        .sheet(isPresented: $contacting) { ContactSysop() }
        .sheet(isPresented: $otherBoards) { OtherBoardsScreen() }
    }
}
