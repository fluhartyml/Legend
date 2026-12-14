//
//  SurveyScreen.swift
//  Legend
//
//  Sysop Menu → Survey Menu: open surveys, past surveys, the ones not in use, and a new one. Each survey opens to its
//  name, use, dates, results (charts) and questions. Legend's wrapper around the portable survey module.
//  REM: his idea, 2026-10-30: "can the survey have a taylored menue for thhe survey engine? maybe it shows past surveys
//  open surveys maybe a survey pie chart or scatterpoint chart?" · "maybe a survey has a calendar or expiration date?"
//  · "build the survey menu".
//  REM: build 13 crashed (2026-10-30 20:51): coming back from a question re-ran the load and replaced the unsaved survey
//  under its text box. So the library loads ONCE, into a store that outlives every screen under this menu, and every
//  change saves itself a second later; there's no unsaved copy to lose.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

@MainActor
final class SurveyStore: ObservableObject {
    @Published var library = SurveyLibrary() { didSet { if loaded { scheduleSave() } } }
    @Published private(set) var loaded = false
    @Published private(set) var saving = false
    @Published private(set) var problem: String?
    private var saved = SurveyLibrary()
    private var pending: Task<Void, Never>?

    var allSaved: Bool { library == saved }

    /// Only the Sysop's saves stick: CloudKit lets only the record's maker, the Sysop, change it.
    private var canSave = false

    func load(sysop: String, myKey: String, canSave: Bool) async {
        guard !loaded else { return }
        self.canSave = canSave
        do {
            library = try await Board.surveyLibrary(sysop: sysop, myKey: myKey)
            saved = library
        } catch {
            problem = Board.explain(error)
        }
        loaded = true
    }

    private func scheduleSave() {
        guard canSave else { return }
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await save()
        }
    }

    private func save() async {
        guard !saving else { return }
        saving = true
        problem = nil
        // REM: keeps going until what's on screen is what's saved, so a change made during a save isn't left behind.
        while library != saved {
            var sending = library
            // Each survey's "saved" time moves only when that survey itself changed.
            for index in sending.surveys.indices {
                let survey = sending.surveys[index]
                if saved.surveys.first(where: { $0.id == survey.id }) != survey { sending.surveys[index].saved = Date() }
            }
            do {
                try await Board.saveSurveyLibrary(sending)
                saved = sending
                if library.surveys.map(\.id) == sending.surveys.map(\.id) {
                    // Show the new saved times without undoing anything typed during the save.
                    for index in library.surveys.indices where library.surveys[index].saved != sending.surveys[index].saved {
                        var survey = library.surveys[index]
                        survey.saved = sending.surveys[index].saved
                        if survey == sending.surveys[index] { library.surveys[index] = survey }
                    }
                }
            } catch {
                problem = Board.explain(error)
                break
            }
        }
        saving = false
    }
}

struct SurveyScreen: View {
    @EnvironmentObject private var session: Session
    @StateObject private var store = SurveyStore()
    @State private var opened: SavedSurvey.ID?

    private var results: SurveyResultsSource {
        SurveyResultsSource(note: "Answers come from new crew members' applications and All crew members surveys.") { saved in
            // REM: each caller's answers, kept to this survey's own questions.
            let prompts = Set(saved.survey.questions.map(\.prompt))
            return try await Board.allCallers()
                .map { $0.answers.filter { prompts.contains($0.question) } }
                .filter { !$0.isEmpty }
        }
    }

    var body: some View {
        MenuFrame(page: "Survey Menu") {
            if !session.can(.surveyMenu) {
                Section { Text("Your security level doesn't open the Survey Menu.").font(AppFont.body) }
            } else if !store.loaded {
                Section { ProgressView() }
            } else {
                Section {
                    ForEach(SurveyStatus.allCases, id: \.self) { status in
                        NavigationLink {
                            SurveyList(library: $store.library, status: status, uses: Board.surveyUses, results: results)
                        } label: {
                            HStack {
                                MenuRow(title: status.label, icon: icon(status))
                                Text("\(store.library.surveys.filter { store.library.status(of: $0) == status }.count)")
                                    .font(AppFont.body).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Button { newSurvey() } label: {
                        MenuRow(title: "New Survey", icon: "plus.circle.fill")
                    }
                    // Blueprint 5.1: the readiness survey, ready-made, for the head coach to edit and put to a use.
                    if session.isSysop {
                        Button { addReadiness() } label: {
                            MenuRow(title: "Add the Readiness Survey", icon: "figure.walk")
                        }
                        .accessibilityIdentifier("addReadinessSurvey")
                        // REM: amber 03.013 (LOCKED): the starter "What do you enjoy?" survey, for the Head Coach to use or edit.
                        Button { addEnjoy() } label: {
                            MenuRow(title: "Add the What Do You Enjoy Survey", icon: "figure.mixed.cardio")
                        }
                        .accessibilityIdentifier("addEnjoySurvey")
                    }
                }
                Section {
                    HStack {
                        Text(!session.isSysop ? "Changes here aren't saved; only the head coach's are."
                             : store.saving ? "Saving…" : store.allSaved ? "All changes saved" : "Saving soon…")
                            .font(AppFont.body).foregroundStyle(.secondary)
                        Spacer()
                        if store.saving { ProgressView() }
                    }
                } footer: {
                    if let problem = store.problem {
                        Text(problem).font(AppFont.body).foregroundStyle(.red)
                    } else {
                        Text("New crew members answer the survey in use for them after the application. Each answer can set flags on their account.")
                            .font(AppFont.body)
                    }
                }
            }
        }
        .navigationDestination(item: $opened) { id in
            if let saved = store.library.surveys.first(where: { $0.id == id }) {
                SavedSurveyEditor(saved: .element(id, in: $store.library.surveys, fallback: saved),
                                  library: $store.library, uses: Board.surveyUses, results: results)
            }
        }
        .task {
            guard session.can(.surveyMenu), let me = session.myKey, let sysop = session.system?.sysop else { return }
            await store.load(sysop: sysop, myKey: me, canSave: session.isSysop)
        }
    }

    /// A new survey opens straight away; it sits under Not in Use until it's put to a use.
    private func newSurvey() {
        let survey = SavedSurvey()
        store.library.surveys.insert(survey, at: 0)
        opened = survey.id
    }

    /// Blueprint 5.1: a copy of the readiness survey opens straight away, under Not in Use until he puts it to a use.
    private func addReadiness() {
        let survey = ReadinessSurvey.make()
        store.library.surveys.insert(survey, at: 0)
        opened = survey.id
    }

    /// Amber 03.013: a copy of the starter "What do you enjoy?" survey opens straight away, under Not in Use until it is put to the setup use.
    private func addEnjoy() {
        let survey = EnjoySurvey.make()
        store.library.surveys.insert(survey, at: 0)
        opened = survey.id
    }

    private func icon(_ status: SurveyStatus) -> String {
        switch status {
        case .open: return "checklist"
        case .past: return "clock.arrow.circlepath"
        case .notInUse: return "tray.full.fill"
        }
    }
}
