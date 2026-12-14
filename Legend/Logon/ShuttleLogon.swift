//
//  ShuttleLogon.swift
//  Legend
//
//  The Shuttle Logon Menu (Renegade's ShuttleLogonMenu): the door before you're in. Sign in with Apple does both
//  of Renegade's choices at once, O1 "sign in" for a known caller and O2 "new user" for everyone else.
//  REM: his word, 2026-10-30: Sign in with Apple must ask for an email address, Share My Email or Hide My Email,
//  "but an email address".
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import AuthenticationServices
import SwiftUI

struct ShuttleLogon: View {
    @EnvironmentObject private var session: Session
    @Environment(\.colorScheme) private var colorScheme
    @State private var problem: String?
    @State private var contacting = false
    @State private var otherBoards = false
    @ObservedObject private var systemName = SystemName.shared
    @ObservedObject private var images = BoardImages.shared
    #if os(tvOS)
    @StateObject private var appleSignIn = AppleSignInRunner()
    #endif

    var body: some View {
        // REM: his words, 2026-11-03: "what if we had a toggle or option for the hero image of a menu to be the menu
        // background image? text may get hidden in the image, how could we handle it?" → the picture fills the screen,
        // and every word and button sits on frosted glass, which blurs whatever is behind it, so the text keeps its
        // contrast on any picture. "im suust worried about the text on the shuttle menu that says sign in ...
        // application next" → that line shares a glass card with Sign in with Apple. System Info → Shuttle Picture as
        // Background turns it off.
        let background = systemName.shuttleBackground
        // REM: Amber 03.004: the built-in Welcome picture (ShuttleDefault) is now a calm, low-detail running track at dusk,
        // REM: replacing the cockpit with its drawn keyboard, which made "Contact the Head Coach" hard to read.
        VStack(alignment: .leading, spacing: 24) {
            // REM: his word, 2026-10-31: the Legend logo sits to the left of the board name, build line and page name.
            // REM: Amber 03.003, LOCKED. His words: "Resize." and "its truncated so its against apple human interface
            // REM: guidelines", then "can accountability stay?" Locked: "Rep Crew" over "Accountability", wrapping by
            // REM: whole words; build number to Settings; "Welcome Screen" removed. The logo sat beside the name and
            // REM: squeezed it until "Accountability" broke mid-word or was cut off. Now the logo sits above the name,
            // REM: so the name has the full width and wraps only between words. Text is never shrunk.
            VStack(alignment: .leading, spacing: 8) {
                // REM: the Sysop's logo (System Info → Logo); his crown until the Sysop picks one.
                if images.image(.logo) != nil {
                    BoardImageView(slot: .logo)
                        .frame(width: 96, height: 96)
                }
                Text(systemName.name)
                    .font(AppFont.title)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .shuttleGlass(background)
            if background {
                Spacer(minLength: 0)
            } else {
                // REM: the board's hero (System Info → Hero Image); the shuttle cockpit until the Sysop picks one.
                HeroView()
            }
            VStack(alignment: .leading, spacing: 16) {
                // REM: "connect" and "users", never "call" or "callers" — nothing dials. His word 2026-10-31: "callers" was "a tad bit deceitful."
                // REM: the Sysop writes this line in System Info → Shuttle Message.
                Text(systemName.shuttleText)
                    .font(AppFont.body)
                    // REM: his feedback, build 44 on the iPhone 11 Pro: "Login text is truncated." The hero's layoutPriority
                    // squeezed this line to one row. The message keeps its full height; the hero (min 220) gives way.
                    .fixedSize(horizontal: false, vertical: true)
                if !background { Spacer(minLength: 0) }
                if let problem {
                    Text(problem).font(AppFont.body).foregroundStyle(.red)
                }
                #if os(tvOS)
                // REM: his report 2026-11-06 21:4x on the Apple TV: "when i focus on the sign in with apple and press
                // center button nothing happens, no sign in dialog or anything as if the button is a placeholder".
                // SwiftUI's SignInWithAppleButton took focus but never started the request on tvOS, so the TV gets a
                // plain Button that runs Apple's ASAuthorizationController itself. Same look, same email scope.
                Button { appleSignIn.start(finished) } label: {
                    Label("Sign in with Apple", systemImage: "apple.logo")
                        .font(AppFont.bodyBold)
                        .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(colorScheme == .dark ? Color.white : Color.black, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("signInWithApple")
                #else
                SignInWithAppleButton(.signIn) { request in
                    request.requestedScopes = [.email]
                } onCompletion: { result in
                    finished(result)
                }
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(height: 56)
                #endif
            }
            .frame(maxWidth: background ? .infinity : nil, alignment: .leading)
            .shuttleGlass(background)
            VStack(spacing: 16) {
                // REM: his word, 2026-10-30: the Shuttle needs a way to reach the Sysop, for someone banned or locked out.
                Button { contacting = true } label: {
                    Label("Contact the Head Coach", systemImage: "envelope.fill").font(AppFont.bodyBold)
                }
                .frame(maxWidth: .infinity)
                // REM: his word, 2026-11-01: the board switcher goes on the Shuttle ("build the hand-off switcher").
                // REM: 2026-11-11: Other Systems is the Legend board switcher; off for the Rep Crew client (Client.isRepCrew).
                if !Client.isRepCrew {
                    Button { otherBoards = true } label: {
                        Label("Other Systems", systemImage: "rectangle.stack.fill").font(AppFont.bodyBold)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .shuttleGlass(background)
        }
        .padding(24)
        .background {
            if background {
                // REM: fills the screen and is cropped to it; the picture is decoration, so VoiceOver skips it.
                GeometryReader { space in
                    images.image(.hero)?
                        .resizable()
                        .scaledToFill()
                        .frame(width: space.size.width, height: space.size.height)
                        .clipped()
                }
                .ignoresSafeArea()
                .accessibilityHidden(true)
            }
        }
        .sheet(isPresented: $contacting) { ContactSysop() }
        .sheet(isPresented: $otherBoards) { OtherBoardsScreen() }
    }

    /// Sign in with Apple finished, from either button.
    private func finished(_ result: Result<ASAuthorization, Error>) {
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
}

#if os(tvOS)
/// Runs Apple's sign-in sheet for the Apple TV's plain Sign in with Apple button.
@MainActor
final class AppleSignInRunner: NSObject, ObservableObject, ASAuthorizationControllerDelegate,
                               ASAuthorizationControllerPresentationContextProviding {
    private var controller: ASAuthorizationController?
    private var done: ((Result<ASAuthorization, Error>) -> Void)?

    func start(_ done: @escaping (Result<ASAuthorization, Error>) -> Void) {
        self.done = done
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.email] // his word 10-30: always ask for an email address
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        self.controller = controller // kept alive until Apple answers
        controller.performRequests()
    }

    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithAuthorization authorization: ASAuthorization) {
        done?(.success(authorization)); finish()
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        done?(.failure(error)); finish()
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }

    private func finish() { controller = nil; done = nil }
}
#endif

private extension View {
    /// A frosted-glass card behind a group of Shuttle words and buttons, when the picture is the background.
    /// Liquid Glass on OS 26 and later; the system's thick material before that. Both blur what's behind them.
    @ViewBuilder
    func shuttleGlass(_ on: Bool) -> AnyView {
        // REM: Amber 03.004, LOCKED. His words: "Need a new welcome screen wallpaper", "we need a new menu walpaper",
        // REM: "lets go with your suggestion". Locked: a calm, low-detail gym or track picture, with the welcome cards on
        // REM: Apple's standard material. The cards now always sit on the material (glass), so every label keeps its
        // REM: contrast in light and dark mode even when the picture isn't the background.
        _ = on
        let card = padding(16)
        if #available(iOS 26, macOS 26, tvOS 26, *) {
            return AnyView(card.glassEffect(.regular, in: .rect(cornerRadius: 20)))
        } else {
            return AnyView(card.background(.thickMaterial, in: RoundedRectangle(cornerRadius: 20)))
        }
    }
}
