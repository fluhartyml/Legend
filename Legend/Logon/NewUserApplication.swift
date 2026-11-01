//
//  NewUserApplication.swift
//  Legend
//
//  The New User Information Menu (Renegade's NewUserInformationMenu, NEWUSERS.PAS): the application,
//  then the Sysop's new user survey (Renegade's NEWUSER.INF infoform), then it's sent.
//  REM: Renegade asks handle, real name, address, phone, birthdate and more. Legend asks only the first two,
//  Claude's pick for the first build; everything else is the Sysop's to ask in the survey.
//  REM: his idea, 2026-10-30: "on renegade the application was configurable by the sysop, i am thinking this is an
//  opporunity to create a survey engine and have the sysop configure a new user survey to ask 'interview' type questions".
//  REM: his complaint, 2026-10-30 ~09:5x: seven photo buttons stuffed into the old application was wrong. The picture and
//  banner come later in the profile popup, never here.

import SwiftUI

struct NewUserApplication: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var systemName = SystemName.shared
    @State private var handle = ""
    @State private var realName = ""
    @State private var survey = Survey()
    @State private var takingSurvey = false
    @State private var sending = false
    @State private var problem: String?

    private var ready: Bool {
        !handle.trimmingCharacters(in: .whitespaces).isEmpty && !realName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            if takingSurvey {
                SurveyRunner(survey: survey) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(systemName.name).font(AppFont.title)
                        BuildLine()
                        Text("New User Survey").font(AppFont.heading).foregroundStyle(.secondary)
                    }
                } onFinish: { result in
                    Task { await send(result) }
                }
                .overlay { if sending { ProgressView() } }
            } else {
                form
            }
        }
        .task {
            // REM: if the survey can't be read, the application still goes through without it.
            survey = (try? await session.newUserSurvey()) ?? Survey()
        }
    }

    private var form: some View {
        MenuFrame(page: "New User Application") {
            Section {
                TextField("Handle", text: $handle)
                    .font(AppFont.body)
                    .capitalizeOnPhone(.words)
                    .autocorrectionDisabled()
            } header: {
                Text("Your name on the system").font(AppFont.body)
            }
            Section {
                TextField("Real name", text: $realName)
                    .font(AppFont.body)
                    .textContentType(.name)
            } header: {
                Text("Your real name").font(AppFont.body)
            } footer: {
                Text("Other users can see both.").font(AppFont.body)
            }
            Section {
                Button {
                    if survey.isEmpty {
                        Task { await send(SurveyResult()) }
                    } else {
                        takingSurvey = true
                    }
                } label: {
                    HStack {
                        Text(survey.isEmpty ? "Send Application" : "Next: New User Survey").font(AppFont.bodyBold)
                        Spacer()
                        if sending { ProgressView() }
                    }
                }
                .disabled(!ready || sending)
            } footer: {
                if let problem {
                    Text(problem).font(AppFont.body).foregroundStyle(.red)
                } else {
                    Text("The Sysop reads every application and validates new users.").font(AppFont.body)
                }
            }
        }
    }

    private func send(_ result: SurveyResult) async {
        sending = true
        problem = nil
        do {
            try await session.apply(handle: handle.trimmingCharacters(in: .whitespaces),
                                    realName: realName.trimmingCharacters(in: .whitespaces),
                                    survey: result)
        } catch {
            // REM: on a failure, back to the form with the reason; the survey is taken again on the next try.
            problem = Board.explain(error)
            takingSurvey = false
        }
        sending = false
    }
}
