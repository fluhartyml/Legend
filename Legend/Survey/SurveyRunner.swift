//
//  SurveyRunner.swift
//  Survey module
//
//  Takes a person through a survey, one question per screen, following the branches. Back undoes a step.
//  Part of the portable module: the host passes its own header and gets a SurveyResult back.

import SwiftUI

struct SurveyRunner<Header: View>: View {
    let survey: Survey
    @ViewBuilder let header: Header
    let onFinish: (SurveyResult) -> Void

    /// The questions shown so far, in order; the last one is on screen.
    @State private var trail: [UUID] = []
    @State private var picks: [UUID: Set<UUID>] = [:]
    @State private var typed: [UUID: String] = [:]

    private var current: SurveyQuestion? { trail.last.flatMap(survey.question) }

    var body: some View {
        List {
            Section { header }
                .listRowBackground(Color.clear)
            if let question = current {
                Section {
                    Text(question.prompt).font(SurveyFont.heading)
                        .fixedSize(horizontal: false, vertical: true)
                } header: {
                    Text("Question \(trail.count)").font(SurveyFont.body)
                }
                Section { answerRows(question) }
                Section {
                    Button(nextStep(after: question) == nil ? "Finish" : "Next") { advance(from: question) }
                        .font(SurveyFont.bodyBold)
                        .disabled(!answered(question))
                    if trail.count > 1 {
                        Button("Back") { trail.removeLast() }
                            .font(SurveyFont.body)
                    }
                }
            }
        }
        .onAppear {
            if trail.isEmpty, let first = survey.questions.first { trail = [first.id] }
            if survey.isEmpty { onFinish(SurveyResult()) }
        }
    }

    @ViewBuilder
    private func answerRows(_ question: SurveyQuestion) -> some View {
        switch question.kind {
        case .pickOne, .pickSeveral:
            ForEach(question.choices) { choice in
                let chosen = picks[question.id, default: []].contains(choice.id)
                Button { toggle(choice, in: question) } label: {
                    HStack {
                        Text(choice.label).font(SurveyFont.body).foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                            .font(SurveyFont.heading)
                            .foregroundStyle(chosen ? Color.accentColor : .secondary)
                    }
                }
            }
        case .shortAnswer:
            TextField("Your answer", text: typedBinding(question.id), axis: .vertical)
                .font(SurveyFont.body)
        case .number:
            TextField("A number", text: typedBinding(question.id))
                .font(SurveyFont.body)
                .phoneKeyboard(.decimalPad)
        }
    }

    private func typedBinding(_ id: UUID) -> Binding<String> {
        Binding(get: { typed[id, default: ""] }, set: { typed[id] = $0 })
    }

    private func toggle(_ choice: SurveyChoice, in question: SurveyQuestion) {
        var set = picks[question.id, default: []]
        if question.kind == .pickOne {
            set = [choice.id]
        } else if set.contains(choice.id) {
            set.remove(choice.id)
        } else {
            set.insert(choice.id)
        }
        picks[question.id] = set
    }

    private func answered(_ question: SurveyQuestion) -> Bool {
        switch question.kind {
        case .pickOne:
            return !picks[question.id, default: []].isEmpty
        case .pickSeveral:
            // REM: "none of these" is a fair answer to pick-several, so an empty pick is allowed.
            return true
        case .shortAnswer:
            return !typed[question.id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .number:
            return Double(typed[question.id, default: ""].replacingOccurrences(of: ",", with: ".")) != nil
        }
    }

    /// The question after this one, or nil when the survey ends.
    private func nextStep(after question: SurveyQuestion) -> SurveyQuestion? {
        var step = question.next
        if question.kind == .pickOne,
           let picked = picks[question.id]?.first,
           let choice = question.choices.first(where: { $0.id == picked }),
           choice.next != .following {
            step = choice.next
        }
        guard let next = survey.resolve(step, after: question) else { return nil }
        // REM: a branch back to a question already asked would loop forever, so it ends the survey instead.
        return trail.contains(next.id) ? nil : next
    }

    private func advance(from question: SurveyQuestion) {
        if let next = nextStep(after: question) {
            trail.append(next.id)
        } else {
            onFinish(result())
        }
    }

    /// Answers and flags from the questions on the path actually taken; a branch backed out of doesn't count.
    private func result() -> SurveyResult {
        var result = SurveyResult()
        var flags = Set<String>()
        for id in trail {
            guard let question = survey.question(id) else { continue }
            switch question.kind {
            case .pickOne, .pickSeveral:
                let chosen = question.choices.filter { picks[id, default: []].contains($0.id) }
                chosen.forEach { flags.formUnion($0.flags) }
                let words = chosen.map(\.label).joined(separator: ", ")
                result.answers.append(SurveyAnswer(question: question.prompt, answer: words.isEmpty ? "None" : words))
            case .shortAnswer, .number:
                result.answers.append(SurveyAnswer(question: question.prompt,
                                                   answer: typed[id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)))
            }
        }
        result.flags = SurveyFlag.sorted(flags)
        return result
    }
}

/// The module's own type sizes, so it carries no dependency on a host app.
/// REM: his house rule: 18 pt is the floor for every piece of text.
enum SurveyFont {
    static let body = Font.system(size: 18)
    static let bodyBold = Font.system(size: 18, weight: .semibold)
    static let heading = Font.system(size: 22, weight: .semibold)
}
