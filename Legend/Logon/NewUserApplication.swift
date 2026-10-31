//
//  NewUserApplication.swift
//  Legend
//
//  The New User Information Menu (Renegade's NewUserInformationMenu, NEWUSERS.PAS): the application.
//  REM: Renegade asks handle, real name, address, phone, birthdate and more. Legend asks only the first two,
//  Claude's pick for the first build; more questions only with his word. The readiness questionnaire
//  (gym or chair path) is its own piece, not built yet.
//  REM: his complaint, 2026-10-30 ~09:5x: seven photo buttons stuffed into the old application was wrong. The picture and
//  banner come later in the profile popup, never here.

import SwiftUI

struct NewUserApplication: View {
    @EnvironmentObject private var session: Session
    @State private var handle = ""
    @State private var realName = ""
    @State private var sending = false
    @State private var problem: String?

    private var ready: Bool {
        !handle.trimmingCharacters(in: .whitespaces).isEmpty && !realName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            MenuFrame(page: "New User Application") {
                Section {
                    TextField("Handle", text: $handle)
                        .font(AppFont.body)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                } header: {
                    Text("Your name on the board").font(AppFont.body)
                }
                Section {
                    TextField("Real name", text: $realName)
                        .font(AppFont.body)
                        .textContentType(.name)
                } header: {
                    Text("Your real name").font(AppFont.body)
                } footer: {
                    Text("Other callers can see both.").font(AppFont.body)
                }
                Section {
                    Button {
                        Task { await send() }
                    } label: {
                        HStack {
                            Text("Send Application").font(AppFont.bodyBold)
                            Spacer()
                            if sending { ProgressView() }
                        }
                    }
                    .disabled(!ready || sending)
                } footer: {
                    if let problem {
                        Text(problem).font(AppFont.body).foregroundStyle(.red)
                    } else {
                        Text("The Sysop reads every application and validates new callers.").font(AppFont.body)
                    }
                }
            }
        }
    }

    private func send() async {
        sending = true
        problem = nil
        do {
            try await session.apply(handle: handle.trimmingCharacters(in: .whitespaces),
                                    realName: realName.trimmingCharacters(in: .whitespaces))
        } catch {
            problem = Board.explain(error)
        }
        sending = false
    }
}
