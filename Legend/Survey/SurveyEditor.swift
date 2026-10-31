//
//  SurveyEditor.swift
//  Survey module
//
//  Where the survey is built: questions in order, each answer's flags and where it leads, and what each flag means.
//  Part of the portable module: the host wraps it, loads the survey and saves it.

import SwiftUI

struct SurveyEditor: View {
    @Binding var survey: Survey

    var body: some View {
        Section {
            ForEach(survey.questions) { question in
                NavigationLink {
                    QuestionEditor(question: .element(question.id, in: $survey.questions, fallback: question), survey: survey)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(question.prompt.isEmpty ? "New question" : question.prompt)
                            .font(SurveyFont.bodyBold)
                            .foregroundStyle(question.prompt.isEmpty ? .secondary : .primary)
                            .lineLimit(2)
                        Text(question.kind.label).font(SurveyFont.body).foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { survey.questions.remove(atOffsets: $0) }
            .onMove { survey.questions.move(fromOffsets: $0, toOffset: $1) }
            Button {
                survey.questions.append(SurveyQuestion())
            } label: {
                Label("Add Question", systemImage: "plus.circle.fill").font(SurveyFont.bodyBold)
            }
        } header: {
            Text("Questions").font(SurveyFont.body)
        } footer: {
            Text("The survey starts at the top question. Swipe to delete; hold and drag to reorder.").font(SurveyFont.body)
        }

        if !survey.flagsInUse.isEmpty {
            Section {
                ForEach(survey.flagsInUse, id: \.self) { flag in
                    HStack(spacing: 14) {
                        Text(flag).font(SurveyFont.bodyBold).monospaced().frame(minWidth: 56, alignment: .leading)
                        TextField("What \(flag) means", text: Binding(
                            get: { survey.flagNames[flag, default: ""] },
                            set: { survey.flagNames[flag] = $0.isEmpty ? nil : $0 }))
                        .font(SurveyFont.body)
                    }
                }
            } header: {
                Text("Flags").font(SurveyFont.body)
            }
        }
    }
}

/// One question: its words, its kind, its answers, and where it leads.
struct QuestionEditor: View {
    @Binding var question: SurveyQuestion
    let survey: Survey

    var body: some View {
        List {
            Section {
                TextField("Question", text: $question.prompt, axis: .vertical).font(SurveyFont.body)
            } header: {
                Text("Question").font(SurveyFont.body)
            }
            Section {
                Picker("Kind", selection: $question.kind) {
                    ForEach(SurveyQuestion.Kind.allCases, id: \.self) { Text($0.label).font(SurveyFont.body).tag($0) }
                }
                .font(SurveyFont.body)
            }
            if question.kind.hasChoices {
                ForEach(question.choices) { choice in
                    ChoiceEditor(choice: .element(choice.id, in: $question.choices, fallback: choice),
                                 branches: question.kind == .pickOne, steps: steps) {
                        question.choices.removeAll { $0.id == choice.id }
                    }
                }
                Section {
                    Button {
                        question.choices.append(SurveyChoice())
                    } label: {
                        Label("Add Answer", systemImage: "plus.circle.fill").font(SurveyFont.bodyBold)
                    }
                }
            }
            Section {
                StepPicker(title: "Then go to", selection: $question.next, steps: steps)
            } footer: {
                Text(question.kind == .pickOne
                     ? "Used when the picked answer doesn't lead somewhere of its own."
                     : "Where every answer to this question leads.")
                .font(SurveyFont.body)
            }
        }
        .navigationTitle("Question")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Every place this question could lead: the next question, any other question, or the end.
    private var steps: [(SurveyStep, String)] {
        var list: [(SurveyStep, String)] = [(.following, "Next question in the list")]
        for other in survey.questions where other.id != question.id {
            list.append((.question(other.id), other.prompt.isEmpty ? "New question" : other.prompt))
        }
        list.append((.finish, "End of survey"))
        return list
    }
}

/// One answer: its words, the flags it sets and, for pick-one questions, where it leads.
private struct ChoiceEditor: View {
    @Binding var choice: SurveyChoice
    let branches: Bool
    let steps: [(SurveyStep, String)]
    let onDelete: () -> Void
    @State private var flagText = ""

    var body: some View {
        Section {
            TextField("Answer", text: $choice.label).font(SurveyFont.body)
            TextField("Flags it sets, like G or AA", text: $flagText)
                .font(SurveyFont.body)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .onChange(of: flagText) { _, text in choice.flags = SurveyFlag.parse(text) }
            if branches {
                StepPicker(title: "This answer goes to", selection: $choice.next, steps: steps)
            }
            Button("Delete Answer", role: .destructive, action: onDelete).font(SurveyFont.body)
        } footer: {
            if !choice.flags.isEmpty {
                Text("Sets \(choice.flags.joined(separator: " "))").font(SurveyFont.body)
            }
        }
        .onAppear { flagText = choice.flags.joined(separator: " ") }
    }
}

private struct StepPicker: View {
    let title: String
    @Binding var selection: SurveyStep
    let steps: [(SurveyStep, String)]

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(steps, id: \.0) { step in
                Text(step.1).font(SurveyFont.body).lineLimit(1).tag(step.0)
            }
        }
        .font(SurveyFont.body)
        .pickerStyle(.navigationLink)
    }
}
