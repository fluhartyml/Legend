//
//  SurveyScreen.swift
//  Legend
//
//  Sysop Menu → New User Survey: the Sysop writes the questions new callers answer after the application
//  (Renegade's NEWUSER.INF). Legend's wrapper around the portable survey module's editor.

import SwiftUI

struct SurveyScreen: View {
    @EnvironmentObject private var session: Session
    @State private var survey = Survey()
    @State private var saved = Survey()
    @State private var loading = true
    @State private var saving = false
    @State private var problem: String?

    var body: some View {
        MenuFrame(page: "New User Survey") {
            if !session.isSysop {
                Section { Text("Only the Sysop can write the new user survey.").font(AppFont.body) }
            } else if loading {
                Section { ProgressView() }
            } else {
                SurveyEditor(survey: $survey)
                Section {
                    Button {
                        Task { await save() }
                    } label: {
                        HStack {
                            Text(survey == saved ? "Saved" : "Save Survey").font(AppFont.bodyBold)
                            Spacer()
                            if saving { ProgressView() }
                        }
                    }
                    .disabled(survey == saved || saving)
                } footer: {
                    if let problem {
                        Text(problem).font(AppFont.body).foregroundStyle(.red)
                    } else {
                        Text("New callers answer it after the application. Each answer can set flags on their account.")
                            .font(AppFont.body)
                    }
                }
            }
        }
        .toolbar { if session.isSysop && !loading { EditButton().font(AppFont.body) } }
        .task { await load() }
    }

    private func load() async {
        guard session.isSysop, let me = session.myKey else { loading = false; return }
        do {
            survey = try await Board.survey(sysop: me, myKey: me)
            saved = survey
        } catch {
            problem = Board.explain(error)
        }
        loading = false
    }

    private func save() async {
        saving = true
        problem = nil
        do {
            try await Board.saveSurvey(survey)
            saved = survey
        } catch {
            problem = Board.explain(error)
        }
        saving = false
    }
}
