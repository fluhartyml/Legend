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
    /// The question the person stopped at with "End / Come back later"; nil when they finished.
    /// REM: his words, 2026-11-01: "end should always leave the door open to come back later if you change you mind"
    /// · "\"end / come back later\" same exit point". Coming back starts at this question.
    var leftAt: UUID?
}

extension SurveyAnswer {
    /// What a skipped question is recorded as. REM: his words, 2026-11-01: "skip would be a (recorderd answer as) \"no comment\"".
    static let noComment = "No comment"
}

enum SurveyFlag {
    /// A flag is 1 to 4 capital letters: A–Z now, AA… and longer later. Stored as its name, never as a bit,
    /// so longer flags need no change to anyone's saved data.
    /// REM: his words, 2026-10-30: "we will start with 26 flags but in the future i want exponential flags like aa ab
    /// ac ad" · and AAA–ZZZ, AAAA–ZZZZ.
    static let maxLength = 4

    /// Words the rule language uses ("level 11 and not X"), so they can never be flags.
    /// REM: his feedback, build 57 (2026-11-02, as navyd1ver): "Theres that NOT TOO again" — a survey answer's flags box
    /// held "not too", which became flags NOT and TOO. NOT can't be a flag; TOO is a real (if accidental) 3-letter flag.
    static let reserved: Set<String> = ["AND", "OR", "NOT", "LEVEL", "ZIP"]

    static func isValid(_ flag: String) -> Bool {
        (1...maxLength).contains(flag.count) && flag.allSatisfy { ("A"..."Z").contains($0) } && !reserved.contains(flag)
    }

    /// Turns typed text ("g, aa x") into flags (["G", "AA", "X"]); anything that isn't a flag is dropped.
    static func parse(_ text: String) -> [String] {
        let words = text.uppercased().split { !$0.isLetter }.map(String.init)
        return sorted(Set(words.filter(isValid)))
    }

    /// REM: GV-120, his word (Legend 177 TestFlight): "How do i edit flags TOO i cant long press there". Survey flags live on
    /// REM: the crew member's own record, which only they can write, so the head coach turns one off with a "-FLAG" mark in
    /// REM: the flags the head coach sets (the same field: nothing new in the iCloud schema). A mark is never a flag itself.
    static func combined(_ survey: [String], _ set: [String]) -> [String] {
        let removed = Set(set.filter { $0.hasPrefix("-") }.map { String($0.dropFirst()) })
        return sorted(Set(survey + set.filter { !$0.hasPrefix("-") }).subtracting(removed))
    }

    /// The head coach's flags as saved: flags first, then "-FLAG" marks, each sorted, nothing that isn't one or the other.
    static func normalized(_ tokens: [String]) -> [String] {
        let added = Set(tokens.filter(isValid))
        let removed = Set(tokens.filter { $0.hasPrefix("-") && isValid(String($0.dropFirst())) })
        return sorted(added) + sorted(Set(removed.map { String($0.dropFirst()) })).map { "-" + $0 }
    }

    /// A before Z before AA before AB: shorter first, then alphabetical.
    static func sorted(_ flags: Set<String>) -> [String] {
        flags.sorted { $0.count != $1.count ? $0.count < $1.count : $0 < $1 }
    }
}

/// One survey kept in the library, with its name and when it was last saved.
struct SavedSurvey: Codable, Equatable, Identifiable {
    var id = UUID()
    var title = "New survey"
    var saved = Date()
    var survey = Survey()
    /// Optional window. Before it opens or after it expires, the survey isn't given to anyone.
    /// REM: his idea, 2026-10-30: "maybe a survey has a calendar or expiration date?"
    var opens: Date?
    var expires: Date?
}

/// Where a survey stands, for the survey menu's lists.
enum SurveyStatus: CaseIterable {
    /// In use, and inside its dates.
    case open
    /// Its expiration date has passed.
    case past
    /// Not put to any use yet, or put to one with an opening date still ahead.
    case notInUse

    var label: String {
        switch self {
        case .open: return "Open Surveys"
        case .past: return "Past Surveys"
        case .notInUse: return "Not in Use"
        }
    }
}

/// Every survey ever written, kept so a past one can be reopened, copied or put back in use.
/// REM: his word, 2026-10-30: "yes keep past surveys".
/// The host decides what a survey is used FOR (new callers, next logon…) and names those uses; the library only
/// remembers which survey fills each one.
struct SurveyLibrary: Codable, Equatable {
    var surveys: [SavedSurvey] = []
    /// Use → the survey that fills it, e.g. "newUser" → a survey's id.
    var assignments: [String: UUID] = [:]

    /// The survey in use for this purpose; empty when none is, or when it's outside its dates.
    func survey(for use: String, now: Date = Date()) -> Survey {
        guard let id = assignments[use], let saved = surveys.first(where: { $0.id == id }),
              status(of: saved, now: now) == .open else { return Survey() }
        return saved.survey
    }

    func status(of saved: SavedSurvey, now: Date = Date()) -> SurveyStatus {
        if let expires = saved.expires, expires <= now { return .past }
        if assignments.values.contains(saved.id), (saved.opens ?? .distantPast) <= now { return .open }
        return .notInUse
    }
}

import SwiftUI

extension Binding where Value: Identifiable {
    /// A binding to the element with this id that can't crash once the element is gone: reads fall back to the
    /// last value, writes to a removed element are dropped.
    /// REM: build 13 crashed (2026-10-30 20:51, his TestFlight): a question's text box finished editing after its
    /// question had left the array, and the index-based binding read past the end. Bind by id, never by index.
    static func element(_ id: Value.ID, in array: Binding<[Value]>, fallback: Value) -> Binding<Value> {
        Binding(get: { array.wrappedValue.first { $0.id == id } ?? fallback },
                set: { new in
                    if let index = array.wrappedValue.firstIndex(where: { $0.id == id }) { array.wrappedValue[index] = new }
                })
    }
}
