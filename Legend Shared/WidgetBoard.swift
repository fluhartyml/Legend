//
//  WidgetBoard.swift
//  Legend (app and widget)
//
//  What the Home Screen widget knows about your challenges' boards, and the + taps waiting for the app.
//
//  REM: amber A-233 (Rep Crew 76380a6 + 1cf83bb), his yes 2026-11-13 18:4x. Rep Crew's features merge into Legend,
//  REM: "legend bbs is the tie breaker", so this is Rep Crew's widget on Legend's own data: the boards are the same ones as
//  REM: Leaderboard → Crew Boards (ChallengeBoards.swift), from Rep Crew's iCloud container (SharedChallenges.swift), and a
//  REM: + tap becomes an ordinary RepEntry on the challenge, exactly like the + buttons on a challenge's page.
//  REM: Rep Crew's asks, 2026-10-29: "show the leaderboard for like an option so you can choose which one to see" · "can
//  REM: widgets have swipe probably to show each checked boxed leaderboards". A widget can't be swiped, so an arrow steps
//  REM: through the ones you check; stack several widgets in a Smart Stack to swipe instead.
//  REM: The app writes this into the shared App Group whenever your reps or a board change; the widget reads it, then asks
//  REM: the crew's iCloud space for anyone's newer reps. Your own row always comes from the app (plus any + taps), so it's
//  REM: right the moment you log.
//  REM: THE + BUTTONS, Rep Crew's asks 2026-10-29: "can the widget update the users challenges?" · "can the widget tell the
//  REM: iphone app?" · "yes do both code it". A tap is saved here as a WidgetTap; the widget adds it to your row and sends your
//  REM: new total to the board right away, then nudges the app (a Darwin notification). The app adds every waiting tap to the
//  REM: challenge as a normal rep entry the next moment it runs (WidgetSync.swift) and removes it here. Your challenges stay
//  REM: where they are, in your private iCloud (ChallengeModels.swift): nothing about where your data lives moved.
//  This file is in both targets (the "Legend Shared" folder); keep it free of anything app-only.
//

import Foundation

struct WidgetBoard: Codable, Identifiable, Equatable {
    /// One exercise, for the + buttons and to tell when the day's goal is met.
    struct Goal: Codable, Equatable {
        var order: Int
        var name: String
        var target: Int
        /// Logged today when the app saved this.
        var today: Int
        /// Checked off today by a matched Health workout (amber 238): met whatever the count.
        var byHealth = false
        /// What one tap adds, in stored units (miles in tenths); 0 means no + button.
        var quickAdd: Int
        /// The button on the medium and large widget, "+10 push-ups", and on the small one, "+10".
        var quickLabel: String
        var shortLabel: String
        /// VoiceOver's name for the button, "Add 10 reps".
        var addLabel: String

        var met: Bool { byHealth || today >= target }
    }

    struct Row: Codable, Equatable, Identifiable {
        var id: String
        var name: String
        var reps: Int
        var complete: Bool
    }

    /// The challenge's crewID: its board's name in Rep Crew's iCloud container.
    var id: String
    var title: String
    var startDate: Date
    var days: Int
    /// ExerciseUnit's raw value: the one unit, or reps when the exercises differ (SharedChallenge.sharedUnit).
    var unit: String
    /// Today's goal across every exercise; nil when the exercises count in different units (SharedChallenge.dailyTotal).
    var dailyTotal: Int?
    /// Your row (its id is your crewKey), and the challenge day it was written on.
    var me: Row
    var meDay = 0
    var goals: [Goal] = []
    /// Everyone else, as the app last loaded them, and the challenge day that was.
    var others: [Row] = []
    var othersDay = 0
    /// Banned by the leader (amber 267): their name shows as "Disqualified", as on the board in the app.
    var disqualified: Set<String> = []

    /// 1-based challenge day today, or nil outside it.
    func dayNumber(on date: Date = .now) -> Int? {
        let cal = Calendar.current
        guard let offset = cal.dateComponents([.day], from: cal.startOfDay(for: startDate), to: cal.startOfDay(for: date)).day,
              offset >= 0, offset < days else { return nil }
        return offset + 1
    }
}

/// A + tap on the widget, waiting for the app to add it.
struct WidgetTap: Codable, Identifiable, Equatable {
    var id = UUID()
    var crewID: String
    var goalOrder: Int
    var goalName: String
    var count: Int
    var at = Date.now
}

extension WidgetBoard {
    /// Taps waiting for the app, today's only.
    func pendingToday(_ taps: [WidgetTap]) -> [WidgetTap] {
        taps.filter { $0.crewID == id && Calendar.current.isDateInToday($0.at) }
    }

    /// Your row and goals with waiting taps added, as of today.
    func withTaps(_ taps: [WidgetTap]) -> (me: Row, goals: [Goal]) {
        let fresh = meDay == dayNumber()
        let pending = pendingToday(taps)
        let goals = self.goals.map { goal in
            var goal = goal
            if !fresh { goal.today = 0; goal.byHealth = false }
            goal.today += pending.filter { $0.goalOrder == goal.order }.reduce(0) { $0 + $1.count }
            return goal
        }
        var me = fresh ? self.me : Row(id: self.me.id, name: self.me.name, reps: 0, complete: false)
        me.reps += pending.reduce(0) { $0 + $1.count }
        if !goals.isEmpty && goals.allSatisfy(\.met) { me.complete = true }
        return (me, goals)
    }
}

enum WidgetBoardStore {
    /// REM: A-233: Legend's App Group, registered with his developer account at his yes (2026-11-13 18:4x).
    static let appGroup = "group.com.sandbox.legendapp"
    static let kind = "LegendCrewBoard"
    /// REM: Rep Crew's container, the same one SharedChallenges.containerID uses (his word 2026-11-08 21:1x: "keep using rep
    /// REM: crews icloud container"), so the widget reads and writes the very boards the app shows.
    static let crewContainerID = "iCloud.com.accountability.dailyrepcrew"
    /// Posted (Darwin, so it crosses processes) after a + tap, for the app if it's running. Named under the App Group
    /// because a sandboxed Mac app may only use Darwin names that start with one of its groups.
    static let tapNotification = "group.com.sandbox.legendapp.widgetTap"
    /// The widget's tap opens its challenge: legendapp://challenge?crew=<crewID> (WidgetSync.swift's WidgetLink).
    /// REM: not Rep Crew's "repcrew" scheme, so the two apps on one phone never answer each other's widget.
    static let urlScheme = "legendapp"

    private static let key = "widgetBoards"
    private static let tapsKey = "widgetTaps"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    static func challengeURL(_ crewID: String) -> URL? {
        var parts = URLComponents()
        parts.scheme = urlScheme
        parts.host = "challenge"
        parts.queryItems = [URLQueryItem(name: "crew", value: crewID)]
        return parts.url
    }

    /// The crewID in a widget's tap, or nil when the URL isn't one.
    static func crewID(in url: URL) -> String? {
        guard url.scheme == urlScheme, url.host == "challenge" else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "crew" }?.value
    }

    static func load() -> [WidgetBoard] {
        guard let data = defaults?.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([WidgetBoard].self, from: data)) ?? []
    }

    /// True when it changed, so the caller knows to refresh the widgets.
    @discardableResult
    static func save(_ boards: [WidgetBoard]) -> Bool {
        guard boards != load(), let data = try? JSONEncoder().encode(boards) else { return false }
        defaults?.set(data, forKey: key)
        return true
    }

    /// Your handle, for a board record the widget starts before the app has posted one today.
    static var myName: String {
        get { defaults?.string(forKey: "myName") ?? "" }
        set { defaults?.set(newValue, forKey: "myName") }
    }

    static func taps() -> [WidgetTap] {
        guard let data = defaults?.data(forKey: tapsKey) else { return [] }
        return (try? JSONDecoder().decode([WidgetTap].self, from: data)) ?? []
    }

    static func addTap(_ tap: WidgetTap) { writeTaps(taps() + [tap]) }

    static func removeTaps(_ ids: Set<UUID>) { writeTaps(taps().filter { !ids.contains($0.id) }) }

    private static func writeTaps(_ taps: [WidgetTap]) {
        if let data = try? JSONEncoder().encode(taps) { defaults?.set(data, forKey: tapsKey) }
    }

    /// Which of the checked boards a widget is showing; keyed by the checked set, so two widgets with different boxes
    /// checked step on their own.
    static func index(for checked: [String]) -> Int { defaults?.integer(forKey: "widgetIndex." + checked.joined(separator: ",")) ?? 0 }
    static func setIndex(_ index: Int, for checked: [String]) { defaults?.set(index, forKey: "widgetIndex." + checked.joined(separator: ",")) }
}
