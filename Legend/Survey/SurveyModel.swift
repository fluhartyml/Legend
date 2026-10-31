//
//  SurveyModel.swift
//  Survey module
//
//  ⚠️ PORTABLE MODULE. Nothing in Legend/Survey/ may use Legend's screens, words or storage: it knows questions,
//  answers and flags, nothing else. The host app supplies the header, saves the survey and keeps the results.
//  REM: his word, 2026-10-30: "keep the survey module available in case we want to add it to smittys app the
//  sandbox is our proving ground".
//  REM: his design, 2026-10-30: "ask one question to a host of survey questions that some answers can trigger a-z
//  acs flags that are also stored in the user account that will later open menu commands or allow like users to be
//  matched up". Renegade's model: NEWUSER.INF after the application, answers kept for the sysop, A–Z AR flags.

import Foundation

/// A survey: questions that can branch, and answers that can set flags.
struct Survey: Codable, Equatable {
    var questions: [SurveyQuestion] = []
    /// What each flag means, written by whoever builds the survey: "G" → "Gym".
    var flagNames: [String: String] = [:]

    var isEmpty: Bool { questions.isEmpty }

    func question(_ id: UUID) -> SurveyQuestion? { questions.first { $0.id == id } }

    /// Every flag any answer can set, A before B before AA.
    var flagsInUse: [String] {
        SurveyFlag.sorted(Set(questions.flatMap { $0.choices.flatMap(\.flags) }))
    }

    /// Where a step leads: a question, or nil for the end of the survey.
    func resolve(_ step: SurveyStep, after question: SurveyQuestion) -> SurveyQuestion? {
        switch step {
        case .finish:
            return nil
        case .question(let id):
            return self.question(id)
        case .following:
            guard let index = questions.firstIndex(where: { $0.id == question.id }), index + 1 < questions.count else { return nil }
            return questions[index + 1]
        }
    }
}

struct SurveyQuestion: Codable, Equatable, Identifiable {
    enum Kind: String, Codable, CaseIterable {
        case pickOne, pickSeveral, shortAnswer, number

        var label: String {
            switch self {
            case .pickOne: return "Pick one"
            case .pickSeveral: return "Pick several"
            case .shortAnswer: return "Short answer"
            case .number: return "Number"
            }
        }

        var hasChoices: Bool { self == .pickOne || self == .pickSeveral }
    }

    var id = UUID()
    var prompt = ""
    var kind: Kind = .pickOne
    var choices: [SurveyChoice] = []
    /// Where to go after this question. For "pick one", a choice's own step wins when it has one.
    var next: SurveyStep = .following
}

struct SurveyChoice: Codable, Equatable, Identifiable {
    var id = UUID()
    var label = ""
    /// Flags this answer turns on.
    var flags: [String] = []
    /// "Pick one" only: where this answer leads. This is how one question opens a host of others.
    var next: SurveyStep = .following
}

/// Where the survey goes next.
enum SurveyStep: Codable, Hashable {
    /// The next question in the list.
    case following
    case question(UUID)
    case finish
}

/// One answered question, kept as words so it still reads right if the survey is edited later.
struct SurveyAnswer: Codable, Equatable, Hashable {
    var question: String
    var answer: String
}

/// What one person's run through the survey produced.
struct SurveyResult: Codable, Equatable {
    var answers: [SurveyAnswer] = []
    var flags: [String] = []
}

enum SurveyFlag {
    /// A flag is 1 to 4 capital letters: A–Z now, AA… and longer later. Stored as its name, never as a bit,
    /// so longer flags need no change to anyone's saved data.
    /// REM: his words, 2026-10-30: "we will start with 26 flags but in the future i want exponential flags like aa ab
    /// ac ad" · and AAA–ZZZ, AAAA–ZZZZ.
    static let maxLength = 4

    static func isValid(_ flag: String) -> Bool {
        (1...maxLength).contains(flag.count) && flag.allSatisfy { ("A"..."Z").contains($0) }
    }

    /// Turns typed text ("g, aa x") into flags (["G", "AA", "X"]); anything that isn't a flag is dropped.
    static func parse(_ text: String) -> [String] {
        let words = text.uppercased().split { !$0.isLetter }.map(String.init)
        return sorted(Set(words.filter(isValid)))
    }

    /// A before Z before AA before AB: shorter first, then alphabetical.
    static func sorted(_ flags: Set<String>) -> [String] {
        flags.sorted { $0.count != $1.count ? $0.count < $1.count : $0 < $1 }
    }
}
