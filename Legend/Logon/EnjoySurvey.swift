//
//  EnjoySurvey.swift
//  Legend
//
//  Amber 03.013 (LOCKED): "What do you enjoy?" is a survey from the survey engine, not a fixed page, and the app ships the
//  first one, a starter the Head Coach either uses as it is or edits.
//  REM: Michael, Dec 13: "these what do you like questions have sub raidio buttons after you toggle - we will need to
//  REM: discuss the what do you like survey (it probably is a survey from the survey engine and not a static page" ·
//  REM: "yes but we provide the first new crew member survey the head coach either uses it or modifys it" · "031 lock it".
//  REM: Past decisions: Oct 30 survey engine (answers branch, answers set A–Z flags); Nov 10 (GV-015, GV-001) the welcome
//  REM: questions become a survey the Head Coach sets up, run as part of in-processing.
//  REM: Built from ExerciseKind so there is one list of activities and follow-up questions, not two. One question per
//  REM: screen: "Do you enjoy, or want to try, walking and running?" Yes opens that activity's follow-ups; Not for me goes
//  REM: to the next activity. The starter keeps your answers on this device. Only a survey the Head Coach puts to the
//  REM: "What do you enjoy?" use is also kept with your account, like any survey, and the User Agreement says so.
//

import Foundation

enum EnjoySurvey {
    static let title = "What do you enjoy?"
    static let yes = "Yes"
    static let notForMe = "Not for me"

    /// The same ids every time, so the starter is the same survey on every device and a place left in it still fits.
    static func stable(_ name: String) -> UUID {
        var a: UInt64 = 0xcbf29ce484222325
        var b: UInt64 = 0x84222325cbf29ce4
        for byte in name.utf8 {
            a = (a ^ UInt64(byte)) &* 0x100000001b3
            b = ((b &+ UInt64(byte)) &* 0x100000001b3) ^ a
        }
        let hex = String(format: "%016llX%016llX", a, b)
        let p = Array(hex)
        let text = String(p[0..<8]) + "-" + String(p[8..<12]) + "-" + String(p[12..<16]) + "-" + String(p[16..<20]) + "-" + String(p[20..<32])
        return UUID(uuidString: text) ?? UUID()
    }

    static let starterID = stable("enjoy-starter")

    private static func phrase(_ kind: ExerciseKind) -> String {
        switch kind {
        case .strength: "strength exercises"
        case .walkingRunning: "walking and running"
        case .chair: "chair exercises"
        case .cycling: "cycling"
        case .swimming: "swimming"
        case .yogaStretching: "yoga and stretching"
        }
    }

    static func gatePrompt(_ kind: ExerciseKind) -> String { "Do you enjoy, or want to try, \(phrase(kind))?" }
    static func followUpPrompt(_ kind: ExerciseKind, _ question: ExerciseQuestion) -> String { "\(kind.title): \(question.text)" }

    /// Gentlest activity first, as the checklist always was.
    static var starter: Survey {
        let kinds = Array(ExerciseKind.allCases)
        func gateID(_ kind: ExerciseKind) -> UUID { stable("gate-\(kind.rawValue)") }
        var questions: [SurveyQuestion] = []
        for (index, kind) in kinds.enumerated() {
            let after: SurveyStep = index + 1 < kinds.count ? .question(gateID(kinds[index + 1])) : .finish
            let followUps = kind.questions
            let firstStep: SurveyStep = followUps.first.map { .question(stable("q-\(kind.rawValue)-\($0.id)")) } ?? after
            questions.append(SurveyQuestion(
                id: gateID(kind), prompt: gatePrompt(kind), kind: .pickOne,
                choices: [SurveyChoice(id: stable("c-\(kind.rawValue)-yes"), label: yes, flags: [], next: firstStep),
                          SurveyChoice(id: stable("c-\(kind.rawValue)-no"), label: notForMe, flags: [], next: after)],
                next: after))
            for (position, question) in followUps.enumerated() {
                let last = position + 1 == followUps.count
                questions.append(SurveyQuestion(
                    id: stable("q-\(kind.rawValue)-\(question.id)"), prompt: followUpPrompt(kind, question), kind: .pickOne,
                    choices: question.choices.map {
                        SurveyChoice(id: stable("c-\(kind.rawValue)-\(question.id)-\($0.id)"), label: $0.text, flags: [], next: .following)
                    },
                    next: last ? after : .question(stable("q-\(kind.rawValue)-\(followUps[position + 1].id)"))))
            }
        }
        return Survey(questions: questions, flagNames: [:])
    }

    /// A copy for the Head Coach's library, to use as it is or edit (the Survey Menu's "Add the What Do You Enjoy Survey").
    static func make() -> SavedSurvey { SavedSurvey(title: title, survey: starter) }

    /// What the answers mean on this device: the kinds you said yes to and the follow-up answers, in the place New Challenge
    /// and Settings read them. A survey the Head Coach rewrote entirely (no question the starter asked) changes nothing here.
    static func apply(_ result: SurveyResult) {
        var said: [String: String] = [:]
        for answer in result.answers { said[answer.question] = answer.answer }
        var kinds = Set<ExerciseKind>()
        var answers: [String: String] = [:]
        var asked = false
        for kind in ExerciseKind.allCases {
            guard let reply = said[gatePrompt(kind)] else { continue }
            asked = true
            guard reply == yes else { continue }
            kinds.insert(kind)
            for question in kind.questions {
                if let text = said[followUpPrompt(kind, question)], let choice = question.choices.first(where: { $0.text == text }) {
                    answers[question.id] = choice.id
                }
            }
        }
        guard asked else { return }
        let defaults = UserDefaults.standard
        defaults.set(ExerciseKind.store(kinds), forKey: ExerciseKind.storageKey)
        defaults.set(answers.keys.sorted().map { "\($0)=\(answers[$0] ?? "")" }.joined(separator: "\n"), forKey: ExerciseAnswers.storageKey)
    }
}
