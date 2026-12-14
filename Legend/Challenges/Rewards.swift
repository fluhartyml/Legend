//
//  Rewards.swift
//  Legend
//
//  Points, awards and weekly leagues, for bragging rights. Leaderboard → High Scores.
//
//  REM: amber 232 (checklist #22, Rep Crew 705b0bc). His Rep Crew words, 2026-10-29: "we neeed a level reward system" ·
//  REM: "the levels could possibly be a leaderboard on its own" · "for 'bragging rights'" · "level points for winning
//  REM: challenges" · "an award system" · "begiinner advanced intermediate leaderboards" · "yes code it". His Legend
//  REM: direction 2026-10-30: "the points leaderboard first, with swipeable sheets of each challenge's leaderboard behind
//  REM: it" — so this is the High Scores row, ahead of Challenge Boards (229). Settled 2026-11-08 by the merge ruling.
//  REM: SEPARATE FROM ACCESS LEVELS. Points never unlock anything. The points level is "Rep Level" so it never reads as
//  REM: the board's access level.
//  REM: Points (Rep Crew's numbers): 10 each day you meet every goal of a challenge · 25 a 7-day streak · 100 at 30 days ·
//  REM: 50 finishing a challenge with the goal met on at least half its days · awards when a shared challenge ends: Most
//  REM: Reps 100 · Iron Streak 75 · Early Bird 75 · Every Day 50. Rep Level = 1 + every 100 points.
//  REM: NOT IN LEGEND (yet): Rep Crew's widget (25) points — Legend has no widget; it joins with its screen. Lobby share
//  REM: (5, once a day you share) joined with amber 283, the Feed tab's Your Level (LevelFeed.swift). The starting league comes from Settings → Your Level (amber 234).
//  REM: Rep Crew's banned list and blocks — Legend's blocks are Legend member keys, which Rep Crew's container doesn't
//  REM: know (same gap as 214); they come with the move back to Rep Crew.
//  REM: NO SERVER, NO NEW iCLOUD TYPE (his word 21:3x). Each device works out its own points and saves one card in Rep
//  REM: Crew's container exactly as Rep Crew does: a CrewMessage, kind "points", record "points.<member ID>", board
//  REM: "points", numbers as JSON. So Legend and Rep Crew people share one league. Only a card its member wrote counts.
//  REM: LEAGUES: groups of about 30 by a fixed shuffle of member IDs, reset Monday; the top few move up (with at least 1
//  REM: point), the bottom few move down. Up to 5, never more than a third of the group. No place labels.
//

import CloudKit
import SwiftData
import SwiftUI

enum League: String, CaseIterable, Codable, Identifiable {
    case beginner, intermediate, advanced

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var up: League? { self == .beginner ? .intermediate : self == .intermediate ? .advanced : nil }
    var down: League? { self == .advanced ? .intermediate : self == .intermediate ? .beginner : nil }
}

/// How hard you train: Beginner, Intermediate, Advanced. It sets the league you start in.
/// REM: amber 234 (checklist #24, Rep Crew e706105), his word 2026-10-29: "beginner intermediate and advanced" — the same
/// REM: three as the leagues. Same raw values and key ("fitnessLevel") as Rep Crew; Rep Crew's old four still read
/// REM: (Starter → Beginner, Steady → Intermediate, Strong or Elite → Advanced). Rep Crew picks it in the Lobby; Legend
/// REM: has no Lobby, so it's in Settings. Your league moves on its own after your first week.
enum FitnessLevel: CaseIterable, Identifiable, RawRepresentable {
    case beginner, intermediate, advanced

    static let key = "fitnessLevel"

    init?(rawValue: String) {
        switch rawValue {
        case "beginner", "starter": self = .beginner
        case "intermediate", "steady": self = .intermediate
        case "advanced", "strong", "elite": self = .advanced
        default: return nil
        }
    }

    var rawValue: String {
        switch self {
        case .beginner: "beginner"
        case .intermediate: "intermediate"
        case .advanced: "advanced"
        }
    }

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var blurb: String {
        switch self {
        case .beginner: "Just getting going: walks, light moves"
        case .intermediate: "Working out most weeks"
        case .advanced: "Training hard and often"
        }
    }

    var league: League {
        switch self {
        case .beginner: .beginner
        case .intermediate: .intermediate
        case .advanced: .advanced
        }
    }
}

/// Settings → Your Level.
struct FitnessLevelSection: View {
    @EnvironmentObject private var session: Session
    @AppStorage(FitnessLevel.key) private var stored = FitnessLevel.beginner.rawValue
    private var level: FitnessLevel { FitnessLevel(rawValue: stored) ?? .beginner }
    /// Blueprint 5.2 / 5.3: what your survey answers say.
    private var categories: [String] { ReadinessSurvey.categories(session.flags) }
    private var suggested: FitnessLevel? { ReadinessSurvey.suggestedLevel(session.flags) }

    var body: some View {
        Section {
            Picker(selection: $stored) {
                ForEach(FitnessLevel.allCases) { Text($0.title).font(AppFont.body).tag($0.rawValue) }
            } label: {
                Text("Level").font(AppFont.body)
            }
            .accessibilityIdentifier("fitnessLevel")
            Text(level.blurb).font(AppFont.body).foregroundStyle(.secondary)
            if let suggested {
                Text("Your survey suggests \(suggested.title).").font(AppFont.body)
                if suggested != level {
                    Button("Use \(suggested.title)") { stored = suggested.rawValue }.font(AppFont.bodyBold)
                }
            }
            if !categories.isEmpty {
                Text("Your categories: \(categories.joined(separator: ", "))").font(AppFont.body)
                    .accessibilityIdentifier("surveyCategories")
            }
        } header: {
            Text("Your Level").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            Text("Sets the league you start in on Statistics. After your first week, the league moves with your points.").font(AppFont.body)
        }
        // An old saved level ("steady") matches no picker tag; rewrite it once as its new name.
        .onAppear { if stored != level.rawValue { stored = level.rawValue } }
    }
}

enum Award: String, CaseIterable, Codable, Identifiable {
    case mostReps, ironStreak, earlyBird, everyDay

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mostReps: "Most Reps"
        case .ironStreak: "Iron Streak"
        case .earlyBird: "Early Bird"
        case .everyDay: "Every Day"
        }
    }

    var symbol: String {
        switch self {
        case .mostReps: "trophy.fill"
        case .ironStreak: "flame.fill"
        case .earlyBird: "sunrise.fill"
        case .everyDay: "checkmark.seal.fill"
        }
    }

    var points: Int {
        switch self {
        case .mostReps: 100
        case .ironStreak, .earlyBird: 75
        case .everyDay: 50
        }
    }

    var blurb: String {
        switch self {
        case .mostReps: "The highest total by the last day."
        case .ironStreak: "The longest run of days without a miss."
        case .earlyBird: "First to finish on the most days."
        case .everyDay: "Met the goal on every day of the challenge."
        }
    }
}

/// One member's numbers, as saved for everyone to see. Same fields as Rep Crew's card.
struct RewardCard: Codable, Equatable {
    var league = League.beginner.rawValue
    var total = 0
    var week = ""
    var weekPoints = 0
    var lastWeek = ""
    var lastLeague = ""
    var lastWeekPoints = 0
    /// Award raw value → times won.
    var awards: [String: Int] = [:]

    var repLevel: Int { 1 + total / 100 }
    var leagueValue: League { League(rawValue: league) ?? .beginner }
}

struct RewardEntry: Identifiable {
    let id: String
    let name: String
    let card: RewardCard
}

enum Rewards {
    static let board = "points"
    static let leagueKey = "rewardLeague"
    private static let processedWeekKey = "rewardWeekProcessed"
    private static let lastKey = "rewardLastWeek"
    private static let groupSize = 30

    private static var defaults: UserDefaults { .standard }

    /// Weeks start Monday.
    static var calendar: Calendar {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .current
        return cal
    }

    static func weekKey(_ date: Date) -> String {
        let cal = calendar
        return "\(cal.component(.yearForWeekOfYear, from: date))-W\(cal.component(.weekOfYear, from: date))"
    }

    /// Your league; before your first week it's where your level puts you (amber 234).
    static var league: League {
        if let saved = defaults.string(forKey: leagueKey), let league = League(rawValue: saved) { return league }
        return (FitnessLevel(rawValue: defaults.string(forKey: FitnessLevel.key) ?? "") ?? .beginner).league
    }

    // MARK: Points

    struct Event {
        let date: Date
        let points: Int
    }

    /// Every point this device knows you earned, each with the day it was earned.
    @MainActor
    static func events(_ challenges: [Challenge], lobbyDays: Set<Date> = [], weighInDays: Set<Date> = [], locatedOn: Date? = nil, emailVerifiedOn: Date? = nil) -> [Event] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        var events: [Event] = []
        for challenge in challenges {
            var run = 0
            var scheduled = 0
            for offset in 0..<max(challenge.days, 0) {
                guard let day = cal.date(byAdding: .day, value: offset, to: challenge.startDate), day <= today else { break }
                guard challenge.isScheduled(on: day) else { continue }
                scheduled += 1
                if challenge.isComplete(on: day) {
                    events.append(Event(date: day, points: 10))
                    run += 1
                    if run == 7 { events.append(Event(date: day, points: 25)) }
                    if run == 30 { events.append(Event(date: day, points: 100)) }
                } else if day < today {
                    run = 0
                }
            }
            // The day after it ends (or today, if it was archived early).
            let ended = min(cal.date(byAdding: .day, value: 1, to: challenge.lastDay) ?? today, today)
            if challenge.isFinished, scheduled > 0, challenge.completedDays * 2 >= scheduled {
                events.append(Event(date: ended, points: 50))
            }
            for award in cachedAwards(challenge.crewID) ?? [] {
                events.append(Event(date: ended, points: award.points))
            }
        }
        // Rep Crew's 5 points each day you share to the Lobby (amber 283).
        events += lobbyDays.map { Event(date: $0, points: 5) }
        // REM: his word 2026-11-14 11:1x: "yes 5 points" — 5 points each day you log your weight (once a day, like the
        // REM: Lobby share). Days come from Log Weight saves on this device (weighInDaysKey).
        events += weighInDays.map { Event(date: $0, points: 5) }
        // REM: amber 294 (checklist #84), his word 2026-11-02: "maybe they get 5 xp points for each or 10 xp for location
        // REM: verification 10xp for email verification and 50 xp if you do them all and 100xp bonus if you sign up for the
        // REM: mailing list", and 2026-11-08: "its a bonus if you do them all then you get more than if you do one at a
        // REM: time" → 10 location, 10 email, +50 for both (70), 100 mailing list. XP = these points (Rep Level).
        // REM: Built: 10 for location, once, on the day your ZIP was first read from your location. Email (10) and the
        // REM: +50 for both: built 2026-11-13 with email verification (amber 118, EmailVerification.swift). There is no
        // REM: mailing list yet, so its 100 waits for one.
        if let locatedOn { events.append(Event(date: locatedOn, points: 10)) }
        // REM: A-118: 10 for email, and the +50 bonus on the day the second of the two (location, email) was verified.
        if let emailVerifiedOn { events.append(Event(date: emailVerifiedOn, points: 10)) }
        if let locatedOn, let emailVerifiedOn { events.append(Event(date: max(locatedOn, emailVerifiedOn), points: 50)) }
        return events
    }

    // MARK: Awards

    private static func awardsKey(_ crewID: String) -> String { "awards.\(crewID)" }

    /// Nil until worked out once, after the challenge ends.
    static func cachedAwards(_ crewID: String) -> [Award]? {
        guard !crewID.isEmpty, let saved = defaults.string(forKey: awardsKey(crewID)) else { return nil }
        return saved.split(separator: ",").compactMap { Award(rawValue: String($0)) }
    }

    /// Reads everyone's days from iCloud and returns the awards you won. Nil when iCloud didn't answer.
    @MainActor
    static func workOutAwards(for challenge: Challenge, myID: String) async -> [Award]? {
        let space = SharedChallenges.space
        let query = CKQuery(recordType: LegendTypes.progress, predicate: NSPredicate(format: "crewID == %@", challenge.crewID))
        var records: [CKRecord] = []
        do {
            var (results, cursor) = try await space.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
            records += results.compactMap { try? $0.1.get() }
            while let next = cursor {
                (results, cursor) = try await space.records(continuingMatchFrom: next)
                records += results.compactMap { try? $0.1.get() }
            }
        } catch let error as CKError where error.code == .unknownItem {
            // Nobody ever logged.
        } catch {
            return nil
        }

        var totals: [String: Int] = [:]
        var doneDays: [String: Set<Int>] = [:]
        var firstByDay: [Int: (id: String, at: Date)] = [:]
        for record in records {
            guard let id = record["memberID"] as? String, SharedChallenges.creator(of: record, crewKey: myID) == id,
                  let day = record["dayNumber"] as? Int, day >= 1, day <= challenge.days else { continue }
            totals[id, default: 0] += record["reps"] as? Int ?? 0
            guard (record["complete"] as? Int ?? 0) == 1 else { continue }
            doneDays[id, default: []].insert(day)
            let at = record.modificationDate ?? .distantFuture
            if at < firstByDay[day]?.at ?? .distantFuture { firstByDay[day] = (id, at) }
        }
        // This device's own days are the truth for you.
        totals[myID] = challenge.allGoals.flatMap(\.allEntries)
            .filter { challenge.dayNumber(on: $0.loggedAt) != nil }.reduce(0) { $0 + $1.count }

        func longestRun(_ days: Set<Int>) -> Int {
            var best = 0, run = 0
            for day in 1...max(challenge.days, 1) {
                run = days.contains(day) ? run + 1 : 0
                best = max(best, run)
            }
            return best
        }
        let people = Set(totals.keys).union(doneDays.keys)
        let streaks = Dictionary(uniqueKeysWithValues: people.map { ($0, longestRun(doneDays[$0] ?? [])) })
        var earlyWins: [String: Int] = [:]
        for (_, first) in firstByDay { earlyWins[first.id, default: 0] += 1 }

        var won: [Award] = []
        let hasRivals = people.count > 1
        if hasRivals, let best = totals.values.max(), best > 0, totals[myID] == best { won.append(.mostReps) }
        if hasRivals, let best = streaks.values.max(), best >= 2, streaks[myID] == best { won.append(.ironStreak) }
        if hasRivals, let best = earlyWins.values.max(), best > 0, earlyWins[myID] == best { won.append(.earlyBird) }
        if challenge.completedDays >= challenge.days || doneDays[myID]?.count == challenge.days { won.append(.everyDay) }
        return won
    }

    // MARK: Cards

    private static func recordID(_ memberID: String) -> CKRecord.ID { CKRecord.ID(recordName: "points.\(memberID)") }

    /// Everyone's card that its own member wrote.
    static func loadCards(crewKey: String) async -> [RewardEntry] {
        let query = CKQuery(recordType: LegendTypes.crewMessage, predicate: NSPredicate(format: "crewID == %@", board))
        guard let (results, _) = try? await SharedChallenges.space.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
        else { return [] }
        return results.compactMap { try? $0.1.get() }.compactMap { record in
            guard (record["kind"] as? String) == "points",
                  let sender = record["senderID"] as? String, SharedChallenges.creator(of: record, crewKey: crewKey) == sender,
                  let text = record["text"] as? String,
                  let card = try? JSONDecoder().decode(RewardCard.self, from: Data(text.utf8)) else { return nil }
            return RewardEntry(id: sender, name: record["senderName"] as? String ?? "", card: card)
        }
    }

    private static func save(_ card: RewardCard, myID: String, name: String) async {
        guard let json = try? JSONEncoder().encode(card), let text = String(data: json, encoding: .utf8) else { return }
        let record = CKRecord(recordType: LegendTypes.crewMessage, recordID: recordID(myID))
        record["crewID"] = board
        record["text"] = text
        record["senderID"] = myID
        record["senderName"] = name
        record["kind"] = "points"
        record["toID"] = "everyone"
        record["sentAt"] = Date.now
        record["title"] = "⭐ \(name)"
        _ = try? await SharedChallenges.space.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    // MARK: Groups of about 30

    /// A fixed number from a string (Swift's own hash changes every launch). Same as Rep Crew's, so both apps group alike.
    private static func stableHash(_ text: String) -> UInt64 {
        text.utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    }

    static func group(of myID: String, among ids: Set<String>, week: String) -> Set<String> {
        let sorted = ids.union([myID]).sorted { stableHash($0 + week) < stableHash($1 + week) }
        let groups = max(1, Int((Double(sorted.count) / Double(groupSize)).rounded(.up)))
        guard let mine = sorted.firstIndex(of: myID) else { return [myID] }
        return Set(sorted.enumerated().filter { $0.offset % groups == mine % groups }.map(\.element))
    }

    static func movers(_ count: Int) -> Int { min(5, count / 3) }

    // MARK: Sync

    struct LastWeek: Codable {
        var week: String
        var league: String
        var points: Int
    }

    /// The day you first verified your ZIP from your location, kept so the 10 points are counted once (amber 294).
    static let locatedOnKey = "pointsLocatedOn"

    /// The days you logged your weight in Legend, 5 points each, once a day (his word 2026-11-14).
    static let weighInDaysKey = "pointsWeighInDays"

    static var weighInDays: Set<Date> {
        let saved = defaults.array(forKey: weighInDaysKey) as? [Double] ?? []
        return Set(saved.map { Date(timeIntervalSinceReferenceDate: $0) })
    }

    /// Called after a weight is saved to Health: marks today as a weigh-in day.
    static func noteWeighIn(_ date: Date = .now) {
        var days = weighInDays
        days.insert(Calendar.current.startOfDay(for: date))
        defaults.set(days.map(\.timeIntervalSinceReferenceDate).sorted(), forKey: weighInDaysKey)
    }

    /// Works out your points, moves you up or down at the start of a new week, and saves your card.
    @MainActor
    static func sync(_ challenges: [Challenge], handle: String, locationVerified: Bool = false) async {
        if locationVerified, defaults.object(forKey: locatedOnKey) == nil { defaults.set(Date.now, forKey: locatedOnKey) }
        guard let myID = await SharedChallenges.crewKey() else { return }
        for challenge in challenges where challenge.isFinished && !challenge.crewID.isEmpty && cachedAwards(challenge.crewID) == nil {
            if let won = await workOutAwards(for: challenge, myID: myID) {
                defaults.set(won.map(\.rawValue).joined(separator: ","), forKey: awardsKey(challenge.crewID))
            }
        }
        let lobby = await SharedChallenges.lobbyPosts(crewKey: myID, moderators: SharedChallenges.headCoachIDs) ?? []
        let lobbyDays = Set(lobby.filter { $0.senderID == myID }.map { Calendar.current.startOfDay(for: $0.sentAt) })
        let locatedOn = UserDefaults.standard.object(forKey: locatedOnKey) as? Date
        #if os(tvOS)
        let emailOn: Date? = nil
        #else
        let emailOn = EmailVerification.verifiedOn
        #endif
        let events = events(challenges, lobbyDays: lobbyDays, weighInDays: weighInDays, locatedOn: locatedOn, emailVerifiedOn: emailOn)
        let cal = Calendar.current
        let now = Date.now
        let thisWeek = weekKey(now)
        let previousWeek = weekKey(cal.date(byAdding: .day, value: -7, to: now) ?? now)
        let cards = await loadCards(crewKey: myID)
        var league = league

        if defaults.string(forKey: processedWeekKey) != thisWeek {
            if defaults.string(forKey: processedWeekKey) != nil {
                let mine = events.filter { weekKey($0.date) == previousWeek }.reduce(0) { $0 + $1.points }
                var points: [String: Int] = [:]
                for entry in cards where entry.id != myID {
                    if entry.card.week == previousWeek && entry.card.league == league.rawValue {
                        points[entry.id] = entry.card.weekPoints
                    } else if entry.card.lastWeek == previousWeek && entry.card.lastLeague == league.rawValue {
                        points[entry.id] = entry.card.lastWeekPoints
                    }
                }
                points[myID] = mine
                let ranked = group(of: myID, among: Set(points.keys), week: previousWeek)
                    .sorted { (points[$0] ?? 0, $1) > (points[$1] ?? 0, $0) }
                let moving = movers(ranked.count)
                if let place = ranked.firstIndex(of: myID) {
                    let last = LastWeek(week: previousWeek, league: league.rawValue, points: mine)
                    if let json = try? JSONEncoder().encode(last) { defaults.set(json, forKey: lastKey) }
                    if place < moving, mine > 0, let up = league.up { league = up }
                    else if place >= ranked.count - moving, let down = league.down { league = down }
                }
            }
            defaults.set(thisWeek, forKey: processedWeekKey)
            defaults.set(league.rawValue, forKey: leagueKey)
        }

        var card = RewardCard()
        card.league = league.rawValue
        card.total = events.reduce(0) { $0 + $1.points }
        card.week = thisWeek
        card.weekPoints = events.filter { weekKey($0.date) == thisWeek }.reduce(0) { $0 + $1.points }
        if let data = defaults.data(forKey: lastKey), let last = try? JSONDecoder().decode(LastWeek.self, from: data) {
            card.lastWeek = last.week
            card.lastLeague = last.league
            card.lastWeekPoints = last.points
        }
        for challenge in challenges {
            for award in cachedAwards(challenge.crewID) ?? [] { card.awards[award.rawValue, default: 0] += 1 }
        }
        let name = handle.trimmingCharacters(in: .whitespaces)
        let shownName = name.isEmpty ? "A member" : name
        let saved = cards.first { $0.id == myID }
        if saved?.card != card || saved?.name != shownName { await save(card, myID: myID, name: shownName) }
    }
}

// MARK: - High Scores screen

struct HighScoresView: View {
    @State private var reload = 0

    var body: some View {
        List {
            HighScoresSections(reload: reload)
            HighScoresExplainers()
        }
        // REM: Amber 03.015 restore, Michael Dec 14: "Baseball leags are still exercising." and "Games i meant were bbs door games." Leagues, weekly points,
        // REM: moving up and down, places like "3rd of 30" and the awards (Most Reps, Early Bird) are exercise, so they are back. Only BBS door-game wording changed (03.005).
        // REM: Amber 03.015, Michael Dec 14: "I think points are better than scores because you earn points for doing things like email verification or logging weight"
        .navigationTitle("Points")
        #if !os(tvOS)
        .refreshable { reload += 1 }
        #endif
    }
}

/// Your league card, This Week and All Time, as list sections, so the Leaderboard tab shows them directly (LF-007).
/// REM: LF-007, his words (Legend 175): "This probably shouldnt be hidden behind a reveal". High Scores was a row on the
/// REM: Leaderboard tab; now its content is the top of that tab, with Door Scores and Challenge Boards below it.
struct HighScoresSections: View {
    /// Bumped by pull to refresh; loads again.
    var reload = 0
    @Query(sort: \Challenge.startDate, order: .reverse) private var challenges: [Challenge]
    @EnvironmentObject private var session: Session
    @AppStorage(Rewards.leagueKey) private var leagueRaw = ""
    @State private var entries: [RewardEntry] = []
    @State private var myID = ""
    @State private var loaded = false

    private var league: League { League(rawValue: leagueRaw) ?? Rewards.league }
    private var me: RewardCard? { entries.first { $0.id == myID }?.card }
    private var thisWeek: String { Rewards.weekKey(.now) }

    /// Your group of about 30 in your league this week, by this week's points.
    private var weekly: [RewardEntry] {
        let inLeague = entries.filter { $0.card.week == thisWeek && $0.card.league == league.rawValue }
        let group = Rewards.group(of: myID, among: Set(inLeague.map(\.id)), week: thisWeek)
        return inLeague.filter { group.contains($0.id) }
            .sorted { $0.card.weekPoints != $1.card.weekPoints ? $0.card.weekPoints > $1.card.weekPoints : $0.name < $1.name }
    }

    private var allTime: [RewardEntry] {
        Array(entries.sorted { $0.card.total != $1.card.total ? $0.card.total > $1.card.total : $0.name < $1.name }.prefix(30))
    }

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(league.title) League").font(AppFont.title)
                Text("This week: \(me?.weekPoints ?? 0) points").font(AppFont.bodyBold)
                Text("Rep Level \(me?.repLevel ?? 1) · \(me?.total ?? 0) points in all").font(AppFont.body).foregroundStyle(.secondary)
                if let me { AwardBadges(awards: me.awards) }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            // One load per appearance or refresh: the card is always there, so the task lives on it.
            .task(id: reload) { await load() }
        }

        Section {
            if !loaded {
                EmptyLine("Loading…", icon: "star.circle")
            } else if weekly.isEmpty {
                EmptyLine("No one has points in your league this week yet.", icon: "star.circle")
            }
            ForEach(weekly) { entry in row(entry, value: "\(entry.card.weekPoints) points") }
        } header: {
            Text("This Week").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            let moving = Rewards.movers(weekly.count)
            Text(moving > 0
                 ? "Starts fresh every Monday. At the end of the week the top \(moving) move up a league and the bottom \(moving) move down."
                 : "Starts fresh every Monday. Once your group has a few more people, the top and bottom of each week move up and down a league.")
                .font(AppFont.body)
        }

        Section {
            ForEach(allTime) { entry in row(entry, value: "Rep Level \(entry.card.repLevel)") }
        } header: {
            Text("All Time").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
    }

    private func load() async {
        await Rewards.sync(challenges, handle: session.me?.handle ?? "", locationVerified: session.me?.zipVerified == true)
        myID = await SharedChallenges.crewKey() ?? ""
        entries = await Rewards.loadCards(crewKey: myID)
        loaded = true
    }

    private func row(_ entry: RewardEntry, value: String) -> some View {
        let isMe = entry.id == myID
        return HStack {
            Text(isMe ? "You" : (entry.name.isEmpty ? "A member" : entry.name)).font(isMe ? AppFont.bodyBold : AppFont.body).lineLimit(1)
            Spacer()
            Text(value).font(AppFont.bodyBold).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

/// How to Earn Points and the awards, after the boards.
struct HighScoresExplainers: View {
    var body: some View {
        Section {
            earn("Meet every goal of a challenge for the day", 10)
            earn("A 7-day streak in a challenge", 25)
            earn("A 30-day streak in a challenge", 100)
            earn("Finish a challenge, meeting the goal on at least half its days", 50)
            earn("Log your weight, once a day", 5)
        } header: {
            Text("How to Earn Points").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            Text("Every 100 points is a Rep Level. Points are for bragging rights; they don't change what you can do.").font(AppFont.body)
        }

        Section {
            ForEach(Award.allCases) { award in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: award.symbol).font(AppFont.heading).foregroundStyle(.orange).frame(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(award.title) · \(award.points) points").font(AppFont.bodyBold)
                        Text(award.blurb).font(AppFont.body).foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("Awards When a Shared Challenge Ends").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
    }

    private func earn(_ text: String, _ points: Int) -> some View {
        HStack(alignment: .top) {
            Text(text).font(AppFont.body)
            Spacer()
            Text("\(points)").font(AppFont.bodyBold).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Award badges, "×2" when won more than once.
struct AwardBadges: View {
    let awards: [String: Int]

    var body: some View {
        let won = Award.allCases.filter { (awards[$0.rawValue] ?? 0) > 0 }
        if !won.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(won) { award in
                    let times = awards[award.rawValue] ?? 0
                    Label(times > 1 ? "\(award.title) ×\(times)" : award.title, systemImage: award.symbol).font(AppFont.body)
                }
            }
        }
    }
}
