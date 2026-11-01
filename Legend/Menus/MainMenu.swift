//
//  MainMenu.swift
//  Legend
//
//  The Home tab: the menus that aren't a tab of their own. It only jumps to them (Renegade's -^ "go to menu").
//  Inbox, Lobby, Leaderboards and your profile live in their tabs now, so they're not repeated here.
//  REM: his TestFlight note, 2026-10-30 07:14: "map out a bbs structure so commands arnt listed in multiple
//  areas. Commands are menu commands." · his word: "model the app around the Renegade menu system".

import SwiftUI

struct MainMenu: View {
    @EnvironmentObject private var session: Session

    var body: some View {
        MenuFrame(page: "Home") {
            if !session.isValidated {
                Section {
                    Text("Your application is with the Sysop. Pull down to check again.").font(AppFont.body)
                }
            }
            // REM: his "end should always leave the door open to come back later" (2026-11-01): a survey left with
            // End / Come back later waits here until it's finished.
            if session.me?.surveyLeftAt != nil {
                Section {
                    NavigationLink { FinishSurveyScreen() } label: {
                        MenuRow(title: "Finish the New User Survey", icon: "list.bullet.clipboard.fill")
                    }
                }
            }
            Section {
                if session.can(.messageMenu) {
                    NavigationLink { MessageMenu() } label: { MenuRow(title: "Message Menu", icon: "envelope.fill", renegade: "M") }
                }
                if session.can(.doorsMenu) {
                    NavigationLink { DoorsMenu() } label: { MenuRow(title: "Doors Menu", icon: "flag.checkered", renegade: "D") }
                }
                if session.can(.filesMenu) {
                    NavigationLink { FilesMenu() } label: { MenuRow(title: "Files Menu", icon: "books.vertical.fill", renegade: "F") }
                }
                // REM: his word, 2026-11-01: "i want a link tree to be the same weight as message bses or file base menu".
                // Planned until its screen is built ("we will go over each menu item to build everything out").
                if session.can(.linkTreeMenu) {
                    PlannedRow(title: "Link Tree Menu", icon: "link")
                }
                if session.can(.usersMenu) {
                    NavigationLink { UsersMenu() } label: { MenuRow(title: "Users Menu", icon: "person.3.fill", renegade: "O") }
                }
            }
            Section {
                // REM: the sysop's menu is its own branch (Renegade's * commands), behind its ACS (Security Levels):
                // Co-Sysops and the Sysop to start.
                if session.can(.sysopMenu) {
                    NavigationLink { SysopMenu() } label: { MenuRow(title: "Sysop Menu", icon: "key.fill", renegade: "*") }
                }
            }
        }
        .refreshable { try? await session.refreshAccess() }
    }
}

/// A new user survey left with End / Come back later, picked up at the question where it stopped.
struct FinishSurveyScreen: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var systemName = SystemName.shared
    @State private var survey: Survey?
    @State private var sending = false
    @State private var problem: String?

    var body: some View {
        Group {
            if let problem {
                MenuFrame(page: "New User Survey") {
                    Section { Text(problem).font(AppFont.body).foregroundStyle(.red) }
                }
            } else if let survey, !survey.isEmpty {
                SurveyRunner(survey: survey, startAt: session.me?.surveyLeftAt) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(systemName.name).font(AppFont.title)
                        BuildLine()
                        Text("New User Survey").font(AppFont.heading).foregroundStyle(.secondary)
                    }
                } onFinish: { result in
                    Task { await send(result) }
                }
                .overlay { if sending { ProgressView() } }
            } else if survey != nil {
                MenuFrame(page: "New User Survey") {
                    Section { Text("The Sysop isn't using this survey any more.").font(AppFont.body) }
                }
            } else {
                ProgressView()
            }
        }
        .task {
            do {
                let loaded = try await session.newUserSurvey()
                survey = loaded
                // REM: the Sysop took the survey down, so there's nothing to come back to: the Home row goes away.
                if loaded.isEmpty { try await session.finishSurvey(SurveyResult()) }
            } catch {
                problem = Board.explain(error)
            }
        }
    }

    private func send(_ result: SurveyResult) async {
        sending = true
        do {
            try await session.finishSurvey(result)
            dismiss()
        } catch {
            problem = Board.explain(error)
        }
        sending = false
    }
}
