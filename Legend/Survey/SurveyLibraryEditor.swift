//
//  SurveyLibraryEditor.swift
//  Survey module
//
//  Every survey kept: open one to edit it, start a new one, copy one to make a variant, choose which is in use,
//  set its dates, and read its results. Part of the portable module: the host names the uses (e.g. "New callers"),
//  saves the library and hands over each survey's answers.
//  REM: his word, 2026-10-30: "yes keep past surveys".

import SwiftUI

/// A use a survey can be put to, named by the host: key "newUser", label "New callers".
struct SurveyUse: Hashable {
    let key: String
    let label: String
}

/// What the host gives the module for a survey's results: who answered it, and a note on where the answers came from.
struct SurveyResultsSource {
    var note: String?
    let load: (SavedSurvey) async throws -> [[SurveyAnswer]]
}

/// The surveys in one status (open, past, not in use).
struct SurveyList: View {
    @Binding var library: SurveyLibrary
    let status: SurveyStatus
    let uses: [SurveyUse]
    let results: SurveyResultsSource

    private var shown: [SavedSurvey] { library.surveys.filter { library.status(of: $0) == status } }

    var body: some View {
        List {
            Section {
                if shown.isEmpty {
                    Text("None.").font(SurveyFont.body).foregroundStyle(.secondary)
                }
                ForEach(shown) { saved in
                    NavigationLink {
                        SavedSurveyEditor(saved: .element(saved.id, in: $library.surveys, fallback: saved),
                                          library: $library, uses: uses, results: results)
                    } label: {
                        SurveyRow(saved: saved, library: library, uses: uses)
                    }
                    // REM: tvOS has no swipe, so Copy and Delete live on press-and-hold there.
                    #if os(tvOS)
                    .contextMenu {
                        Button { copy(saved) } label: { Label("Copy", systemImage: "doc.on.doc") }
                        Button(role: .destructive) { delete(saved) } label: { Label("Delete", systemImage: "trash") }
                    }
                    #else
                    .swipeActions(edge: .leading) {
                        Button { copy(saved) } label: { Label("Copy", systemImage: "doc.on.doc") }.tint(.blue)
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { delete(saved) } label: { Label("Delete", systemImage: "trash") }
                    }
                    #endif
                }
            } footer: {
                #if os(tvOS)
                Text("Press and hold a survey to copy or delete it.").font(SurveyFont.body)
                #else
                Text("Swipe right to copy a survey, left to delete it.").font(SurveyFont.body)
                #endif
            }
        }
        .navigationTitle(status.label)
        .inlineTitleOnPhone()
    }

    private func copy(_ saved: SavedSurvey) {
        var copy = saved
        copy.id = UUID()
        copy.title = saved.title + " (copy)"
        copy.saved = Date()
        // REM: a copy starts unused and undated, so copying a past survey makes a fresh one to reuse.
        copy.opens = nil
        copy.expires = nil
        library.surveys.insert(copy, at: 0)
    }

    private func delete(_ saved: SavedSurvey) {
        library.surveys.removeAll { $0.id == saved.id }
        library.assignments = library.assignments.filter { $0.value != saved.id }
    }
}

/// A survey in a list: its name, what it's used for, its dates, how many questions.
struct SurveyRow: View {
    let saved: SavedSurvey
    let library: SurveyLibrary
    let uses: [SurveyUse]

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(saved.title.isEmpty ? "Untitled survey" : saved.title).font(SurveyFont.bodyBold)
            let inUse = uses.filter { library.assignments[$0.key] == saved.id }.map(\.label)
            if !inUse.isEmpty {
                Text("For \(inUse.joined(separator: ", ").lowercased())").font(SurveyFont.body).foregroundStyle(Color.accentColor)
            }
            if let dates = SurveyRow.dates(saved) {
                Text(dates).font(SurveyFont.body).foregroundStyle(.secondary)
            }
            Text("\(saved.survey.questions.count) questions · saved \(saved.saved.formatted(date: .abbreviated, time: .shortened))")
                .font(SurveyFont.body).foregroundStyle(.secondary)
        }
    }

    static func dates(_ saved: SavedSurvey) -> String? {
        let opens = saved.opens.map { "Opens \($0.formatted(date: .abbreviated, time: .omitted))" }
        let expires = saved.expires.map { "Expires \($0.formatted(date: .abbreviated, time: .omitted))" }
        let both = [opens, expires].compactMap { $0 }
        return both.isEmpty ? nil : both.joined(separator: " · ")
    }
}

/// One survey: its name, what it's used for, its dates, its results, and its questions.
struct SavedSurveyEditor: View {
    @Binding var saved: SavedSurvey
    @Binding var library: SurveyLibrary
    let uses: [SurveyUse]
    let results: SurveyResultsSource

    var body: some View {
        List {
            Section {
                TextField("Survey name", text: $saved.title).font(SurveyFont.bodyBold)
            } header: {
                Text("Name").font(SurveyFont.body)
            }
            Section {
                NavigationLink {
                    SurveyResults(survey: saved.survey, note: results.note) { try await results.load(saved) }
                } label: {
                    Label("Results", systemImage: "chart.bar.fill").font(SurveyFont.bodyBold)
                }
            }
            Section {
                ForEach(uses, id: \.self) { use in
                    Toggle(isOn: Binding(
                        get: { library.assignments[use.key] == saved.id },
                        set: { library.assignments[use.key] = $0 ? saved.id : nil })) {
                        Text("Use for \(use.label.lowercased())").font(SurveyFont.body)
                    }
                }
            } footer: {
                Text("One survey at a time fills each use; turning this on takes it from any other.").font(SurveyFont.body)
            }
            Section {
                DateRow(title: "Opens", date: $saved.opens)
                DateRow(title: "Expires", date: $saved.expires)
            } header: {
                Text("Dates").font(SurveyFont.body)
            } footer: {
                Text("Outside its dates a survey isn't given to anyone. After it expires it moves to Past Surveys.")
                    .font(SurveyFont.body)
            }
            SurveyEditor(survey: $saved.survey)
        }
        .navigationTitle(saved.title.isEmpty ? "Survey" : saved.title)
        .inlineTitleOnPhone()
        .toolbar { EditButtonOnPhone().font(SurveyFont.body) }
    }
}

/// A date that may be unset: a switch to set it, then the date itself.
private struct DateRow: View {
    let title: String
    @Binding var date: Date?

    var body: some View {
        Toggle(isOn: Binding(
            get: { date != nil },
            set: { date = $0 ? Calendar.current.startOfDay(for: Date().addingTimeInterval(86_400)) : nil })) {
            Text(title).font(SurveyFont.body)
        }
        if let current = date {
            #if os(tvOS)
            // REM: tvOS has no DatePicker. The date steps a day or an hour at a time with
            // the remote, which covers the "open on / close on" use without a keyboard.
            VStack(alignment: .leading, spacing: 12) {
                Text(current.formatted(date: .abbreviated, time: .shortened)).font(SurveyFont.body)
                HStack {
                    Button("− Day")  { date = current.addingTimeInterval(-86_400) }
                    Button("+ Day")  { date = current.addingTimeInterval(86_400) }
                    Button("− Hour") { date = current.addingTimeInterval(-3_600) }
                    Button("+ Hour") { date = current.addingTimeInterval(3_600) }
                }
                .font(SurveyFont.body)
            }
            #else
            DatePicker(title, selection: Binding(get: { current }, set: { date = $0 }), displayedComponents: [.date, .hourAndMinute])
                .font(SurveyFont.body)
                .labelsHidden()
            #endif
        }
    }
}
