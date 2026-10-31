//
//  Session.swift
//  Legend
//
//  Where you are in the logon sequence (Renegade's LOGON.PAS): Shuttle → Application (new callers) → on the board.
//  REM: the plan is Workshop/Rep-Crew-Menu-Tree-DRAFT-2026-10-30.html, lines 001–009, "BEFORE YOU'RE IN".

import AuthenticationServices
import Foundation

@MainActor
final class Session: ObservableObject {
    enum Stage: Equatable {
        case connecting
        case shuttle
        case application
        case onBoard
        case trouble(String)
    }

    @Published private(set) var stage: Stage = .connecting
    @Published private(set) var me: Caller?
    @Published private(set) var myKey: String?
    @Published private(set) var isSysop = false
    @Published private(set) var isValidated = false

    /// Your Sign in with Apple ID, kept on this phone so the next launch skips the Shuttle.
    private var appleUserID: String? {
        get { UserDefaults.standard.string(forKey: "appleUserID") }
        set { UserDefaults.standard.set(newValue, forKey: "appleUserID") }
    }

    /// At launch: still signed in with Apple? Then straight onto the board.
    func start() async {
        guard let id = appleUserID else { stage = .shuttle; return }
        // REM: Apple can revoke the sign-in (Settings → Apple Account → Sign in with Apple). Then it's the Shuttle again.
        guard await credentialState(id) == .authorized else {
            appleUserID = nil
            stage = .shuttle
            return
        }
        await enterBoard()
    }

    /// The Shuttle's Sign in with Apple finished.
    func signedIn(_ credential: ASAuthorizationAppleIDCredential) async {
        stage = .connecting
        appleUserID = credential.user
        do {
            try await Board.saveAccount(appleUserID: credential.user, email: credential.email)
            await enterBoard()
        } catch {
            stage = .trouble(Board.explain(error))
        }
    }

    /// Known caller → the board. New caller → the application.
    func enterBoard() async {
        stage = .connecting
        do {
            let key = try await Board.myKey()
            myKey = key
            if let caller = try await Board.caller(key) {
                me = caller
                try await refreshAccess()
                stage = .onBoard
            } else {
                stage = .application
            }
        } catch {
            stage = .trouble(Board.explain(error))
        }
    }

    /// The board's new user survey, if the Sysop has written one. Empty on a board with no Sysop yet.
    func newUserSurvey() async throws -> Survey {
        guard let key = myKey, let sysop = try await Board.sysopKey(myKey: key) else { return Survey() }
        return try await Board.surveyLibrary(sysop: sysop, myKey: key).survey(for: Board.newUserUse.key)
    }

    /// The new user application is sent, with the survey's answers and flags. The first caller ever becomes the Sysop.
    func apply(handle: String, realName: String, survey: SurveyResult = SurveyResult()) async throws {
        guard let key = myKey else { return }
        let caller = Caller(id: key, handle: handle, realName: realName, applied: Date(),
                            flags: survey.flags, answers: survey.answers)
        try await Board.saveCaller(caller)
        _ = try await Board.claimSysop()
        me = caller
        try await refreshAccess()
        stage = .onBoard
    }

    /// Who's the Sysop, and has the Sysop validated you?
    func refreshAccess() async throws {
        guard let key = myKey else { return }
        let sysop = try await Board.sysopKey(myKey: key)
        isSysop = sysop == key
        if isSysop {
            isValidated = true
        } else if let sysop {
            isValidated = try await Board.validated([key], sysop: sysop, myKey: key).contains(key)
        } else {
            isValidated = false
        }
    }

    /// Logoff. Your caller record stays on the board; this phone forgets the sign-in.
    func logoff() {
        appleUserID = nil
        me = nil
        isSysop = false
        isValidated = false
        stage = .shuttle
    }

    private func credentialState(_ id: String) async -> ASAuthorizationAppleIDProvider.CredentialState {
        await withCheckedContinuation { done in
            ASAuthorizationAppleIDProvider().getCredentialState(forUserID: id) { state, _ in
                done.resume(returning: state)
            }
        }
    }
}
