//
//  SurveyScreen.swift
//  Legend
//
//  Sysop Menu → Surveys: every survey the Sysop has written, and which one new callers answer after the application
//  (Renegade's NEWUSER.INF). Legend's wrapper around the portable survey module's library editor.
//  REM: his word, 2026-10-30: "yes keep past surveys".
//  REM: build 13 crashed (2026-10-30 20:51): coming back from a question re-ran the load, the unsaved survey was
//  replaced by the saved one, and the question being typed vanished under its text box. So: load ONCE, and save on
//  every change (a second after typing stops, and when leaving), so there's no unsaved copy to lose.

import SwiftUI

struct SurveyScreen: View {
    @EnvironmentObject private var session: Session
    @State private var library = SurveyLibrary()
    @State private var saved = SurveyLibrary()
    @State private var loaded = false
    @State private var saving = false
    @State private var problem: String?

    var body: some View {
        MenuFrame(page: "Surveys") {
            if !session.isSysop {
                Section { Text("Only the Sysop can write surveys.").font(AppFont.body) }
            } else if !loaded {
                Section { ProgressView() }
            } else {
                SurveyLibraryEditor(library: $library, uses: [Board.newUserUse])
                Section {
                    HStack {
                        Text(saving ? "Saving…" : library == saved ? "All changes saved" : "Not saved yet")
                            .font(AppFont.body).foregroundStyle(.secondary)
                        Spacer()
                        if saving { ProgressView() }
                    }
                } footer: {
                    if let problem {
                        Text(problem).font(AppFont.body).foregroundStyle(.red)
                    } else {
                        Text("New callers answer the survey in use for them after the application. Each answer can set flags on their account.")
                            .font(AppFont.body)
                    }
                }
            }
        }
        .task { await loadOnce() }
        .task(id: library) {
            // REM: saves a second after the last change; a newer change cancels this wait and starts its own.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await save()
        }
        .onDisappear {
            if loaded && library != saved { Task { await save() } }
        }
    }

    private func loadOnce() async {
        guard !loaded else { return }
        guard session.isSysop, let me = session.myKey else { loaded = true; return }
        do {
            library = try await Board.surveyLibrary(sysop: me, myKey: me)
            saved = library
        } catch {
            problem = Board.explain(error)
        }
        loaded = true
    }

    private func save() async {
        guard loaded, session.isSysop, !saving else { return }
        saving = true
        problem = nil
        // REM: keeps going until what's on screen is what's saved, so a change made during a save isn't left behind.
        while library != saved {
            // Each survey's "saved" time moves only when that survey itself changed.
            for index in library.surveys.indices {
                let survey = library.surveys[index]
                if saved.surveys.first(where: { $0.id == survey.id }) != survey { library.surveys[index].saved = Date() }
            }
            let sending = library
            do {
                try await Board.saveSurveyLibrary(sending)
                saved = sending
            } catch {
                problem = Board.explain(error)
                break
            }
        }
        saving = false
    }
}
