//
//  SurveyRunner.swift
//  Survey module
//
//  Takes a person through a survey, one question per screen, following the branches. Back undoes a step.
//  Part of the portable module: the host passes its own header and gets a SurveyResult back.
//  REM: his worry, 2026-11-01: a caller who wants out picks whatever answer ends the survey instead of the honest one.
//  So every question has an honest way out: Skip (recorded "No comment") and End / Come back later (his "skip or end
//  and or come back later"). A result with leftAt set is a survey stopped partway; the host keeps it and passes
//  startAt to pick up there.

import SwiftUI

struct SurveyRunner<Header: View>: View {
    let survey: Survey
    /// Pick up at this question (a survey left with End / Come back later). Nil, or a question since removed: the first.
    var startAt: UUID? = nil
    /// Apple's standard list look on iPhone and iPad (amber 03.013): rows with a check mark, and Continue, Back and Not Now at the bottom.
    var standard = false
    private var isStandard: Bool {
        #if os(iOS)
        return standard
        #else
        return false
        #endif
    }
    @ViewBuilder let header: Header
    let onFinish: (SurveyResult) -> Void

    /// The questions shown so far, in order; the last one is on screen.
    @State private var trail: [UUID] = []
    @State private var picks: [UUID: Set<UUID>] = [:]
    @State private var typed: [UUID: String] = [:]
    /// Questions passed with Skip. Answering one later (after Back) takes it off.
    @State private var skipped: Set<UUID> = []
    /// True for the short beat between tapping a pick-one card and moving on, so a second tap can't jump two steps.
    @State private var advancing = false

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
                    // REM: GV-001 (Gymverse sheet, idea only): a step counter, "3 of 12". Branches change the road ahead,
                    // REM: so the total is the questions asked so far plus the ones on the road from here; it can move.
                    Text("\(trail.count) of \(trail.count + stepsAhead(from: question))").font(SurveyFont.body)
                        .accessibilityLabel("Question \(trail.count) of \(trail.count + stepsAhead(from: question))")
                }
                Section { answerRows(question) }
                if !isStandard {
                Section {
                    // REM: GV-001: a pick-one card moves on by itself, so Next shows there only once it has an answer
                    // REM: (coming back with Back), to go on without changing it.
                    if question.kind != .pickOne || answered(question) {
                    Button(nextStep(after: question) == nil ? "Finish" : "Next") {
                        skipped.remove(question.id)
                        advance(from: question)
                    }
                        .font(SurveyFont.bodyBold)
                        .disabled(!answered(question))
                    }
                    if trail.count > 1 {
                        Button("Back") { trail.removeLast() }
                            .font(SurveyFont.body)
                    }
                }
                Section {
                    Button("Skip") { skip(question) }
                        .font(SurveyFont.body)
                    Button("End / Come back later") { onFinish(result(leftAt: question.id)) }
                        .font(SurveyFont.body)
                } footer: {
                    Text("Skip saves \"\(SurveyAnswer.noComment)\". End / Come back later keeps your place.")
                        .font(SurveyFont.body)
                }
                }
            }
        }
        .safeAreaInset(edge: .bottom) { bottomBar() }
        .onAppear {
            if trail.isEmpty {
                let start = startAt.flatMap(survey.question) ?? survey.questions.first
                if let start { trail = [start.id] }
            }
            if survey.isEmpty { onFinish(SurveyResult()) }
        }
    }

    /// Pass this question with "No comment". An answer's branch isn't taken, so it goes where the question goes.
    private func skip(_ question: SurveyQuestion) {
        skipped.insert(question.id)
        picks[question.id] = nil
        typed[question.id] = nil
        advance(from: question)
    }

    @ViewBuilder
    private func answerRows(_ question: SurveyQuestion) -> some View {
        switch question.kind {
        case .pickOne, .pickSeveral:
            // REM: GV-001: big tap cards. Tapping a pick-one card moves on by itself after a short beat, so the check
            // REM: shows first; pick-several cards stay put (more than one can be picked) and use Next.
            if isStandard {
                ForEach(question.choices) { choice in standardRow(choice, in: question) }
            } else {
            ForEach(question.choices) { choice in
                let chosen = picks[question.id, default: []].contains(choice.id)
                Button { tapCard(choice, in: question) } label: {
                    HStack(spacing: 12) {
                        Text(choice.label).font(SurveyFont.heading).foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                            .font(SurveyFont.heading)
                            .foregroundStyle(chosen ? Color.accentColor : .secondary)
                    }
                    .padding(.vertical, 18)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14)
                        .fill(chosen ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.12)))
                    .overlay(RoundedRectangle(cornerRadius: 14)
                        .stroke(chosen ? Color.accentColor : .clear, lineWidth: 2))
                    .contentShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .disabled(advancing)
                .listRowBackground(Color.clear)
                .surveyCardRow()
                .accessibilityAddTraits(chosen ? .isSelected : [])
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

    /// Standard row (amber 03.013): the answer in plain text with a check mark on the right when it is chosen, like Settings.
    private func standardRow(_ choice: SurveyChoice, in question: SurveyQuestion) -> some View {
        let chosen = picks[question.id, default: []].contains(choice.id)
        return Button { toggle(choice, in: question) } label: {
            HStack {
                Text(choice.label).font(SurveyFont.body).foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if chosen {
                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint).accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    @ViewBuilder
    private func bottomBar() -> some View {
        #if os(iOS)
        if isStandard, let question = current {
            VStack(spacing: 8) {
                Button {
                    skipped.remove(question.id)
                    advance(from: question)
                } label: {
                    Text("Continue").font(SurveyFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!answered(question))
                .accessibilityIdentifier("enjoyContinue")
                if trail.count > 1 {
                    Button("Back") { trail.removeLast() }.font(SurveyFont.body)
                }
                Button("Not Now") { onFinish(result(leftAt: question.id)) }
                    .font(SurveyFont.body)
                    .accessibilityIdentifier("notNowEnjoy")
            }
            .padding()
            .background(.bar)
        }
        #endif
    }

    private func typedBinding(_ id: UUID) -> Binding<String> {
        Binding(get: { typed[id, default: ""] }, set: { typed[id] = $0 })
    }

    /// A card tap: pick it, and for pick-one move on once the check has shown.
    private func tapCard(_ choice: SurveyChoice, in question: SurveyQuestion) {
        toggle(choice, in: question)
        guard question.kind == .pickOne else { return }
        advancing = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            advancing = false
            // The person may have gone Back or ended in the beat; only move on from the question still on screen.
            guard trail.last == question.id else { return }
            skipped.remove(question.id)
            advance(from: question)
        }
    }

    /// How many questions lie ahead on the road from this one, following the picks made so far. Never loops.
    private func stepsAhead(from question: SurveyQuestion) -> Int {
        var seen = Set(trail)
        var count = 0
        var here = question
        while let next = nextStep(after: here, seen: seen) {
            count += 1
            seen.insert(next.id)
            here = next
        }
        return count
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
        nextStep(after: question, seen: Set(trail))
    }

    private func nextStep(after question: SurveyQuestion, seen: Set<UUID>) -> SurveyQuestion? {
        var step = question.next
        if question.kind == .pickOne, !skipped.contains(question.id),
           let picked = picks[question.id]?.first,
           let choice = question.choices.first(where: { $0.id == picked }),
           choice.next != .following {
            step = choice.next
        }
        guard let next = survey.resolve(step, after: question) else { return nil }
        // REM: a branch back to a question already asked would loop forever, so it ends the survey instead.
        return seen.contains(next.id) ? nil : next
    }

    private func advance(from question: SurveyQuestion) {
        if let next = nextStep(after: question) {
            trail.append(next.id)
        } else {
            onFinish(result())
        }
    }

    /// Answers and flags from the questions on the path actually taken; a branch backed out of doesn't count.
    /// Left partway (leftAt): the question on screen isn't answered yet, so it isn't counted.
    private func result(leftAt: UUID? = nil) -> SurveyResult {
        var result = SurveyResult()
        result.leftAt = leftAt
        var flags = Set<String>()
        for id in trail where id != leftAt {
            guard let question = survey.question(id) else { continue }
            if skipped.contains(id) {
                result.answers.append(SurveyAnswer(question: question.prompt, answer: SurveyAnswer.noComment))
                continue
            }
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
/// REM: his house rule: 18 pt is the floor for every piece of text. Scales with the text-size setting (amber 202,
/// his yes 2026-11-08); see AppFont for why the font name is ".AppleSystemUIFont".
enum SurveyFont {
    private static let sf = ".AppleSystemUIFont"
    static let body = Font.custom(sf, size: 18, relativeTo: .body)
    static let bodyBold = Font.custom(sf, size: 18, relativeTo: .body).weight(.semibold)
    static let heading = Font.custom(sf, size: 22, relativeTo: .title3).weight(.semibold)
}

private extension View {
    /// A card row with no line under it. tvOS lists draw no separators (and lack the modifier), so it's left as is there.
    @ViewBuilder func surveyCardRow() -> some View {
        #if os(tvOS)
        self
        #else
        self.listRowSeparator(.hidden)
        #endif
    }
}
