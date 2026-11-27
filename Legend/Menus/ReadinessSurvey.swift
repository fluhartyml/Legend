//
//  ReadinessSurvey.swift
//  Legend
//
//  Merge blueprint 5.1–5.3 (amber D-003, D-008, D-009, E-001): the readiness survey, its flags, and the level it suggests.
//  REM: Michael 2026-10-30: "a questionnaire like an honor system survey - prt is too involved and is probably geared more
//  REM: toards professionals. im looking more toards mall walkers and church groups".
//  REM: 5.1 says "Built in the Survey editor as content, not new code". The survey library is the head coach's own record,
//  REM: so Claude can't write it into iCloud for him. This file is only the CONTENT, offered as a ready-made survey: the
//  REM: Survey Menu's "Add the Readiness Survey" puts a copy in his library, where he edits it like any other survey and
//  REM: puts it to a use (New users) himself. Nothing here runs a survey; the portable Survey module does.
//  REM: First question, his words: "are you geared more toards exercising in a gym or low impact chair exercising".
//  REM: Spelling evened out for shipped text ("toward"); the meaning is his. Gym and home-gym answers branch to gym
//  REM: questions, the chair answer to at-home questions with everyday objects (milk jugs, canned soups). Each choice has a
//  REM: gentle option beside the strong one (Rep Crew wording rule: Grandma, the kids and the fighter alike). Nothing
//  REM: from Health is asked. The open question asks about goals, not health: answers sit in world-readable records
//  REM: (SECURITY-AUDIT C1), so the survey never invites medical detail.
//  REM: 5.2: answers set flags; flagNames turn them into plain category names ("G" = Gym).
//  REM: 5.3: the level flags (BEG, INT, ADV) suggest Beginner, Intermediate or Advanced (settled 2026-11-26: the survey
//  REM: suggests, not the leader). Michael 2026-10-29: "the user can overide though". See FitnessLevel.applySurvey.
//

import Foundation

enum ReadinessSurvey {
    static let title = "Readiness Survey"

    /// Category flags and what they're called.
    static let flagNames: [String: String] = [
        "G": "Gym", "H": "Home Gym", "C": "Chair Exercise",
        "W": "Walking", "S": "Strength", "F": "Stretching",
        "BEG": "Beginner", "INT": "Intermediate", "ADV": "Advanced",
    ]

    /// The level flags, gentlest first.
    static let levelFlags: [(flag: String, level: FitnessLevel)] = [("BEG", .beginner), ("INT", .intermediate), ("ADV", .advanced)]

    /// A fresh copy for the head coach's library (new IDs every time, so two copies never share a question).
    static func make() -> SavedSurvey {
        let gymOften = UUID(), gymLikes = UUID(), chairTime = UUID(), chairHome = UUID(), goals = UUID()

        func choice(_ label: String, _ flags: [String], _ next: SurveyStep = .following) -> SurveyChoice {
            SurveyChoice(label: label, flags: flags, next: next)
        }

        let start = SurveyQuestion(
            prompt: "Are you geared more toward exercising in a gym, or low-impact chair exercising?",
            kind: .pickOne,
            choices: [
                choice("In a gym", ["G"], .question(gymOften)),
                choice("In a home gym", ["H"], .question(gymOften)),
                choice("Low-impact chair exercise at home", ["C"], .question(chairTime)),
            ])

        // Gym path
        let often = SurveyQuestion(
            id: gymOften,
            prompt: "How often do you work out now?",
            kind: .pickOne,
            choices: [
                choice("I'm just getting started", ["BEG"]),
                choice("Once or twice a week", ["INT"]),
                choice("Three or more times a week", ["ADV"]),
            ],
            next: .question(gymLikes))
        let likes = SurveyQuestion(
            id: gymLikes,
            prompt: "What do you like to do? Pick any that fit.",
            kind: .pickSeveral,
            choices: [
                choice("Walking or the treadmill", ["W"]),
                choice("Light weights or machines", ["S"]),
                choice("Heavy lifting", ["S"]),
                choice("Stretching", ["F"]),
            ],
            next: .question(goals))

        // Chair path: everyday objects at home
        let time = SurveyQuestion(
            id: chairTime,
            prompt: "How long would you like to move in your chair at a time?",
            kind: .pickOne,
            choices: [
                choice("A few gentle minutes", ["BEG"]),
                choice("About 10 minutes", ["INT"]),
                choice("20 minutes or more", ["ADV"]),
            ],
            next: .question(chairHome))
        let home = SurveyQuestion(
            id: chairHome,
            prompt: "Which of these do you have at home to exercise with? Pick any that fit.",
            kind: .pickSeveral,
            choices: [
                choice("Canned soups", ["S"]),
                choice("Milk jugs or water bottles", ["S"]),
                choice("A towel", ["F"]),
                choice("Nothing yet, just my arms and legs", []),
            ],
            next: .question(goals))

        let goal = SurveyQuestion(
            id: goals,
            prompt: "What would you like to get out of exercising with a group?",
            kind: .shortAnswer,
            next: .finish)

        var saved = SavedSurvey()
        saved.title = title
        saved.survey = Survey(questions: [start, often, likes, time, home, goal], flagNames: flagNames)
        return saved
    }

    /// 5.2: the person's flags as plain category names, in the survey's order; flags with no name are left out.
    static func categories(_ flags: [String]) -> [String] {
        SurveyFlag.sorted(Set(flags)).compactMap { flagNames[$0] }
    }

    /// 5.3: the highest level flag the person has, or nil.
    static func suggestedLevel(_ flags: [String]) -> FitnessLevel? {
        levelFlags.last { flags.contains($0.flag) }?.level
    }
}

extension FitnessLevel {
    /// The suggestion last applied, so a person's own choice afterward stands until the survey says something new.
    static let surveyAppliedKey = "fitnessLevelFromSurvey"

    /// 5.3: the survey's suggestion becomes your level once; change it in Settings any time and it stays changed.
    static func applySurvey(_ flags: [String]) {
        guard let suggested = ReadinessSurvey.suggestedLevel(flags) else { return }
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: surveyAppliedKey) != suggested.rawValue else { return }
        defaults.set(suggested.rawValue, forKey: key)
        defaults.set(suggested.rawValue, forKey: surveyAppliedKey)
    }
}
