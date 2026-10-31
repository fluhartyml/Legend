//
//  SurveyLibraryEditor.swift
//  Survey module
//
//  Every survey kept: open one to edit it, start a new one, copy one to make a variant, choose which is in use.
//  Part of the portable module: the host names the uses (e.g. "New callers") and saves the library.
//  REM: his word, 2026-10-30: "yes keep past surveys".

import SwiftUI

/// A use a survey can be put to, named by the host: key "newUser", label "New callers".
struct SurveyUse: Hashable {
    let key: String
    let label: String
}

struct SurveyLibraryEditor: View {
    @Binding var library: SurveyLibrary
    let uses: [SurveyUse]

    var body: some View {
        Section {
            ForEach(library.surveys) { saved in
                NavigationLink {
                    SavedSurveyEditor(saved: .element(saved.id, in: $library.surveys, fallback: saved), library: $library, uses: uses)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(saved.title.isEmpty ? "Untitled survey" : saved.title).font(SurveyFont.bodyBold)
                        let inUse = uses.filter { library.assignments[$0.key] == saved.id }.map(\.label)
                        if !inUse.isEmpty {
                            Text("In use: \(inUse.joined(separator: ", "))").font(SurveyFont.body).foregroundStyle(Color.accentColor)
                        }
                        Text("\(saved.survey.questions.count) questions · saved \(saved.saved.formatted(date: .abbreviated, time: .shortened))")
                            .font(SurveyFont.body).foregroundStyle(.secondary)
                    }
                }
                .swipeActions(edge: .leading) {
                    Button { copy(saved) } label: { Label("Copy", systemImage: "doc.on.doc") }.tint(.blue)
                }
            }
            .onDelete(perform: delete)
            Button {
                library.surveys.insert(SavedSurvey(), at: 0)
            } label: {
                Label("New Survey", systemImage: "plus.circle.fill").font(SurveyFont.bodyBold)
            }
        } header: {
            Text("Surveys").font(SurveyFont.body)
        } footer: {
            Text("Swipe right to copy a survey, left to delete it.").font(SurveyFont.body)
        }
    }

    private func copy(_ saved: SavedSurvey) {
        var copy = saved
        copy.id = UUID()
        copy.title = saved.title + " (copy)"
        copy.saved = Date()
        library.surveys.insert(copy, at: 0)
    }

    private func delete(_ offsets: IndexSet) {
        let gone = Set(offsets.map { library.surveys[$0].id })
        library.surveys.remove(atOffsets: offsets)
        library.assignments = library.assignments.filter { !gone.contains($0.value) }
    }
}

/// One survey: its name, what it's used for, and its questions.
struct SavedSurveyEditor: View {
    @Binding var saved: SavedSurvey
    @Binding var library: SurveyLibrary
    let uses: [SurveyUse]

    var body: some View {
        List {
            Section {
                TextField("Survey name", text: $saved.title).font(SurveyFont.bodyBold)
            } header: {
                Text("Name").font(SurveyFont.body)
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
            SurveyEditor(survey: $saved.survey)
        }
        .navigationTitle(saved.title.isEmpty ? "Survey" : saved.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton().font(SurveyFont.body) }
    }
}
