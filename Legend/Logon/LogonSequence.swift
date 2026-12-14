//
//  LogonSequence.swift
//  Legend
//
//  The logon sequence: what a user sees between opening Legend and Home, on the first open of each day.
//  The Sysop sets the steps, their order and which are on (Sysop Menu → Logon Sequence).
//  REM: his vision, 2026-11-01: "a panel of toggle switches set by the sysop tat include everything the end user sees
//  from the launching of the legend app to the 'home screen' or main menu" · "they should also have grabbers to
//  rearrange the sequence order".
//  REM: his correction, 2026-11-01: users sign in with Apple once and never log off; they only open and close the app.
//  So "logon" means opening the app, and his ruling: "first open of the day because every open would end up being
//  every time legend app goes to the background".
//  REM: SUPERSEDED 2026-11-01 ~16:4x by his "make it like my banking app, it logs me off after i swipe the app closed but
//  not if the app goes to the background" · "yes build the fresh launch logon": the sequence runs on each fresh launch.
//  ("users never log off" was his observation of how it worked, not a rule: his "i didnt rule out i stated an observation".)
//  REM: his list, 2026-11-01: "announcements new messages (email and public message boards) new door announcementa
//  files menu announcements new users to legend announcements and sysop defined", after the "All users" survey.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

/// One step of the sequence. A step whose feature isn't built yet can be ordered but not switched on.
enum LogonStep: String, Codable, CaseIterable, Identifiable {
    // REM: GV-128: newGroups and standings added at the end, so saved sequences keep their order (new steps start off there).
    case survey, announcements, newMessages, newDoors, newFiles, newUsers, sysopScreen, oneLiners, lastCallers, newGroups, standings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .survey: return "All Crew Members Survey"
        case .announcements: return "Announcements"
        case .newMessages: return "New Messages"
        // REM: GV-128, his word: "New files and doors needs to be updated ... And new challenges should also be listed". New Users →
        // REM: New Crew Members (GV-111). Case names stay (saved settings use them).
        case .newDoors: return "New Challenges"
        case .newFiles: return "New Files"
        case .newUsers: return "New Crew Members"
        // REM: his feedback, build 56 (2026-11-02): "A sysops screen needs a new name because sysops screen is not
        // intuitive" → "welcome message the screen makes it ambiguous". The case name stays (saved settings use it).
        case .sysopScreen: return "Welcome Message"
        case .oneLiners: return "One-Liners"
        case .lastCallers: return "Last Exercisers"
        // REM: GV-128, his word: "New groups ( i think conferences was the equivalent name) ... and maybe quick lines that
        // REM: show leader boards or rankings?"
        case .newGroups: return "New Groups"
        case .standings: return "Standings"
        }
    }

    var icon: String {
        switch self {
        case .survey: return "list.bullet.clipboard.fill"
        case .announcements: return "megaphone.fill"
        case .newMessages: return "envelope.badge.fill"
        case .newDoors: return "flag.checkered"
        case .newFiles: return "books.vertical.fill"
        case .newUsers: return "person.badge.plus"
        case .sysopScreen: return "key.fill"
        case .oneLiners: return "text.bubble.fill"
        case .lastCallers: return "clock.fill"
        case .newGroups: return "person.3.sequence.fill"
        case .standings: return "chart.bar.fill"
        }
    }

    /// What the step shows the user, for the Sysop's panel.
    var detail: String {
        switch self {
        case .survey: return "The survey set to All crew members, until each crew member has taken it."
        case .announcements: return "Your announcements posted since their last visit."
        case .newMessages: return "Waits on Message Bases and mail: email and public message bases."
        case .newDoors: return "Public challenges shared since their last visit, with a tap to see each one."
        case .newFiles: return "Waits on the Files Menu, hidden for now."
        case .newUsers: return "Who joined since their last visit."
        case .sysopScreen: return "A message you write, with a title and text, in the Welcome Message box further down. Every crew member reads it on the way in."
        case .oneLiners: return "The newest one-liners from crew members on every Legend System, and a line to add their own."
        // REM: his feedback, build 57 (2026-11-02, as navyd1ver): "Last users should also be a log in event as well as here".
        case .lastCallers: return "Up to 10 crew members from the last 24 hours, newest first (incognito crew members included, as on the Crew Members menu)."
        case .newGroups: return "Groups you added since their last visit, with a tap to see each one."
        case .standings: return "Their place in their league group this week, how far it moved since their last visit, and the top three."
        }
    }

    /// Built steps can be switched on. REM: the rest are Legend's R&D planned rows (his exception, 2026-10-30).
    var isBuilt: Bool { ![.newMessages, .newFiles].contains(self) }
}

struct LogonStepSetting: Codable, Equatable, Identifiable {
    var step: LogonStep
    var on: Bool
    /// Who sees this step (AccessRule); nil or empty = everyone.
    var rule: String? = nil
    /// The Sysop's pick for this step: a survey's id (Survey step) or an announcement's id (Announcements step).
    /// Nil = the usual: the survey set to All users / every announcement posted since their last visit.
    /// REM: his feedback, build 56 (2026-11-02): "In addition to the toggles can each section have a picker like to pich
    /// the survey or pick the actual announcement".
    var pick: String? = nil
    var id: String { step.id }
}

/// One announcement the Sysop posts.
struct Announcement: Codable, Equatable, Identifiable {
    var id = UUID()
    var posted = Date()
    var text = ""
    /// Who sees it (AccessRule), e.g. "not X" for mature subject matter; nil or empty = everyone.
    var rule: String? = nil
    /// Covers the screen until each caller accepts it (amber 273, MustRead.swift).
    var mustRead = false
    /// Past this, it shows to no one. Nil = never.
    var expires: Date? = nil
}

extension Announcement {
    // REM: amber 273: read every key as optional, so announcements saved before mustRead / expires existed still read.
    // REM: (A failed read would put the whole logon sequence back to its starting steps.)
    private enum CodingKeys: String, CodingKey { case id, posted, text, rule, mustRead, expires }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        posted = try c.decodeIfPresent(Date.self, forKey: .posted) ?? Date()
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        rule = try c.decodeIfPresent(String.self, forKey: .rule)
        mustRead = try c.decodeIfPresent(Bool.self, forKey: .mustRead) ?? false
        expires = try c.decodeIfPresent(Date.self, forKey: .expires)
    }
}

/// The Sysop's logon sequence, kept on the System record.
struct LogonSettings: Codable, Equatable {
    var steps: [LogonStepSetting] = LogonStep.allCases.map { LogonStepSetting(step: $0, on: $0.isBuilt && $0 != .sysopScreen) }
    var announcements: [Announcement] = []
    var screenTitle = ""
    var screenText = ""
    /// Who sees the Sysop's Screen (AccessRule); nil or empty = everyone.
    var screenRule: String? = nil

    /// Every rule on this sequence reads.
    var rulesRead: Bool {
        (steps.map(\.rule) + announcements.map(\.rule) + [screenRule]).allSatisfy { AccessRule.problem($0 ?? "") == nil }
    }

    /// The saved order, with any step added to Legend since then at the end.
    var ordered: [LogonStepSetting] {
        let missing = LogonStep.allCases.filter { step in !steps.contains { $0.step == step } }
        return steps + missing.map { LogonStepSetting(step: $0, on: false) }
    }

    func isOn(_ step: LogonStep) -> Bool { step.isBuilt && (steps.first { $0.step == step }?.on ?? false) }
}

/// What the user sees, step by step. Steps with nothing new are passed over; the last one leads Home.
struct LogonSequenceView: View {
    @EnvironmentObject private var session: Session
    @State private var pages: [Page] = []
    @State private var index = 0
    @State private var loaded = false
    @State private var problem: String?

    enum Page {
        case survey(UUID, Survey)
        case announcements([Announcement])
        case newUsers([Caller])
        case sysopScreen(String, String)
        case oneLiners([Linchpin.OneLiner])
        case lastCallers([(Caller, Date)])
        case newChallenges([SharedChallenge])
        case newGroups([Conference])
        case standings(Standings)
    }

    var body: some View {
        NavigationStack {
            if let problem {
                MenuFrame(page: "Logon") {
                    Section { Text(problem).font(AppFont.body).foregroundStyle(.red) }
                    Section { continueButton }
                }
            } else if !loaded {
                VStack(spacing: 16) {
                    ProgressView()
                    Text("Logging on…").font(AppFont.body)
                }
            } else if index < pages.count {
                page(pages[index])
            }
        }
        .task { await load() }
    }

    @ViewBuilder
    private func page(_ page: Page) -> some View {
        switch page {
        case .survey(let id, let survey):
            SurveyRunner(survey: survey, startAt: SurveyPlace.get(id)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(System.name).font(AppFont.title)
                    BuildLine()
                    Text("Survey").font(AppFont.heading).foregroundStyle(.secondary)
                }
            } onFinish: { result in
                Task { await record(result, id: id) }
            }
            .id(id)
        case .announcements(let list):
            MenuFrame(page: "Announcements") {
                ForEach(list) { item in
                    Section {
                        Text(item.text).font(AppFont.body).foregroundStyle(.primary)
                    } header: {
                        Text(item.posted.formatted(date: .abbreviated, time: .omitted)).font(AppFont.body)
                    }
                }
                Section { continueButton }
            }
        case .newUsers(let callers):
            MenuFrame(page: "New Crew Members") {
                Section {
                    ForEach(callers) { caller in
                        HStack {
                            Text(caller.handle).font(AppFont.bodyBold)
                            Spacer()
                            if let applied = caller.applied {
                                Text(applied.formatted(date: .abbreviated, time: .omitted)).font(AppFont.body).foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Joined since your last visit").font(AppFont.body)
                }
                Section { continueButton }
            }
        case .sysopScreen(let title, let text):
            MenuFrame(page: title.isEmpty ? "Welcome" : title) {
                Section { Text(text).font(AppFont.body).foregroundStyle(.primary) }
                Section { continueButton }
            }
        case .oneLiners(let lines):
            OneLinersPage(lines: lines) { continueButton }
        case .lastCallers(let list):
            MenuFrame(page: "Last Exercisers") {
                Section {
                    if list.isEmpty {
                        Text("No one else has exercised in the last 24 hours.").font(AppFont.body).foregroundStyle(.secondary)
                    }
                    ForEach(list, id: \.0.id) { caller, when in
                        // REM: 2026-11-11 his 11 Pro: "FluhartyM / L", "the 'l' is orphaned all by itself". The name never
                        // REM: splits: when name and date don't fit side by side, the date drops under the name.
                        HStack(spacing: 12) {
                            CallerAvatar(key: caller.id)
                            ViewThatFits(in: .horizontal) {
                                HStack {
                                    Text(caller.handle).font(AppFont.bodyBold).fixedSize()
                                    Spacer()
                                    Text(when.formatted(date: .abbreviated, time: .shortened)).font(AppFont.body).foregroundStyle(.secondary).fixedSize()
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(caller.handle).font(AppFont.bodyBold).lineLimit(1).minimumScaleFactor(0.6)
                                    Text(when.formatted(date: .abbreviated, time: .shortened)).font(AppFont.body).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Here before you").font(AppFont.body)
                }
                Section { continueButton }
            }
        case .newChallenges(let list):
            MenuFrame(page: "New Challenges") {
                Section {
                    EveryonesChallenges(listings: list)
                } header: {
                    Text("Shared since your last visit").font(AppFont.body)
                }
                Section { continueButton }
            }
        case .newGroups(let list):
            MenuFrame(page: "New Groups") {
                Section {
                    ForEach(list) { conference in
                        NavigationLink { ConferenceScreen(conference: conference) } label: {
                            HStack(spacing: 12) {
                                ConferenceAvatar(conference: conference, size: 44)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(conference.name).font(AppFont.bodyBold).fontDesign(conference.fontChoice.design)
                                    Text(session.isIn(conference) ? "You're in it" : "Not in it yet")
                                        .font(AppFont.body).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Added since your last visit").font(AppFont.body)
                }
                Section { continueButton }
            }
        case .standings(let s):
            // REM: Amber 03.006 (LOCKED), his words: "Looks like its just a portrait model in landscape not optimized for the
            // REM: iphone duo with opened screen". Wide screens (the opened Duo, iPad, a wide Mac window) get two columns:
            // REM: your place on the left, the group's top three on the right; a narrow phone keeps the one column.
            StandingsPage(s: s) { continueButton }
        }
    }

    private var continueButton: some View {
        Button(index + 1 < pages.count && problem == nil ? "Continue" : "Continue to Home") { next() }
            .font(AppFont.bodyBold)
    }

    private func next() {
        problem = nil
        if index + 1 < pages.count { index += 1 } else { session.finishLogon() }
    }

    private func record(_ result: SurveyResult, id: UUID) async {
        do {
            try await session.recordSurvey(result, id: id)
            SurveyPlace.set(result.leftAt, for: id)
            next()
        } catch {
            problem = Board.explain(error)
        }
    }

    /// Builds today's pages from the Sysop's order. Anything that can't be read is passed over, never a wall.
    private func load() async {
        let settings = session.system?.logon ?? LogonSettings()
        // REM: a first-ever logon has no last visit, so "new" means the past week.
        let since = session.lastLogon ?? Date().addingTimeInterval(-7 * 86_400)
        var built: [Page] = []
        for setting in settings.ordered where settings.isOn(setting.step) && session.passes(setting.rule) {
            switch setting.step {
            case .survey:
                // REM: his words, 2026-11-02: "for the surveys i want it to do the user undone manditory surveys first before
                // the sysop defined surveys". The mandatory one (set to All users, not yet taken) first, then the Sysop's pick.
                let mandatory = try? await session.allUsersSurvey()
                if let mandatory { built.append(.survey(mandatory.id, mandatory.survey)) }
                if let pick = setting.pick.flatMap(UUID.init(uuidString:)), pick != mandatory?.id,
                   let found = try? await session.pickedSurvey(pick) {
                    built.append(.survey(found.id, found.survey))
                }
            case .announcements:
                // A picked announcement shows at every logon (until the Sysop changes the pick); otherwise, what's new.
                if let pick = setting.pick.flatMap(UUID.init(uuidString:)) {
                    if let one = settings.announcements.first(where: { $0.id == pick && !$0.text.isEmpty && session.passes($0.rule) }) {
                        built.append(.announcements([one]))
                    }
                } else {
                    let fresh = settings.announcements
                        .filter { $0.posted > since && !$0.text.isEmpty && session.passes($0.rule) }
                        .sorted { $0.posted > $1.posted }
                    if !fresh.isEmpty { built.append(.announcements(fresh)) }
                }
            case .newUsers:
                let callers = ((try? await Board.allCallers()) ?? [])
                    .filter { $0.id != session.myKey && !session.hidden.contains($0.id) && ($0.applied ?? .distantPast) > since }
                    .sorted { ($0.applied ?? .distantPast) > ($1.applied ?? .distantPast) }
                if !callers.isEmpty { built.append(.newUsers(callers)) }
            case .sysopScreen:
                let text = settings.screenText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty, session.passes(settings.screenRule) { built.append(.sysopScreen(settings.screenTitle.trimmingCharacters(in: .whitespaces), text)) }
            case .lastCallers:
                let callers = ((try? await Board.allCallers()) ?? []).filter { $0.id != session.myKey && !session.hidden.contains($0.id) }
                let presence = (try? await Board.presences(callers.map(\.id))) ?? [:]
                // REM: his word 2026-11-13: "the last exerciser should reset and only show within the last 12 or 24 hours"
                // REM: → "yes 24 hours but dont skip it because head coach toggled it on in settings". So: the last
                // REM: 24 hours only, and the screen still shows when it's empty (the head coach turned it on).
                let since = Date.now.addingTimeInterval(-24 * 60 * 60)
                let recent = callers.compactMap { c in presence[c.id]?.lastLogon.map { (c, $0) } }
                    .filter { $0.1 >= since }
                    .sorted { $0.1 > $1.1 }.prefix(10)
                built.append(.lastCallers(Array(recent)))
            case .oneLiners:
                if Client.hides(.oneLiners) { break }
                // Shown even when empty, so the first caller can write the first line.
                built.append(.oneLiners((try? await Linchpin.oneLiners()) ?? []))
            case .newDoors:
                let key = await SharedChallenges.crewKey() ?? ""
                let fresh = await SharedChallenges.publicChallenges(crewKey: key)
                    .filter { $0.leaderID != key && ($0.created ?? .distantPast) > since }
                if !fresh.isEmpty { built.append(.newChallenges(fresh)) }
            case .newGroups:
                let fresh = (session.system?.conferences ?? []).filter { ($0.created ?? .distantPast) > since }
                if !fresh.isEmpty { built.append(.newGroups(fresh)) }
            case .standings:
                if let s = await Standings.load() { built.append(.standings(s)) }
            case .newMessages, .newFiles:
                break
            }
        }
        pages = built
        loaded = true
        if built.isEmpty { session.finishLogon() }
    }
}


/// The Standings logon page. Two columns on a wide screen (700 pt or more, or a regular-width size class, like Home),
/// one column on a phone. REM: Amber 03.006 (LOCKED).
private struct StandingsPage<Continue: View>: View {
    let s: Standings
    @ViewBuilder let continueButton: Continue
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var width: CGFloat = 0

    private var wide: Bool { width >= 700 || (sizeClass == .regular && width == 0) }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(s.league) League").font(AppFont.title)
            Text("You're \(s.place.ordinalText) of \(s.of) this week · \(s.points) points").font(AppFont.bodyBold)
            Text(s.moveText).font(AppFont.body).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var topRows: some View {
        ForEach(Array(s.top.enumerated()), id: \.offset) { i, line in
            HStack {
                Text("\(i + 1). \(line.name)").font(line.isMe ? AppFont.bodyBold : AppFont.body).lineLimit(1)
                Spacer()
                Text("\(line.points) points").font(AppFont.bodyBold).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
        }
    }

    var body: some View {
        Group {
            if wide {
                HStack(alignment: .top, spacing: 0) {
                    MenuFrame(page: "Standings") {
                        Section { summary }
                        Section { continueButton }
                    }
                    List {
                        Section { topRows } header: { Text("Top of your group").font(AppFont.body) }
                    }
                }
            } else {
                MenuFrame(page: "Standings") {
                    Section { summary }
                    Section { topRows } header: { Text("Top of your group").font(AppFont.body) }
                    Section { continueButton }
                }
            }
        }
        .background(GeometryReader { geo in Color.clear.onAppear { width = geo.size.width }.onChange(of: geo.size.width) { _, w in width = w } })
    }
}

/// The sign-in routine's Standings: your place in your league group this week (the same group as High Scores),
/// how far it moved since you last saw it, and the group's top three.
/// REM: GV-128, his word: "maybe quick lines that show leader boards or rankings?" The last place seen is kept on this device.
struct Standings {
    struct Line { let name: String; let points: Int; let isMe: Bool }
    let league: String
    let place: Int
    let of: Int
    let points: Int
    /// Places moved up since the last look (negative = down); nil = first look this week.
    let moved: Int?
    let top: [Line]

    var moveText: String {
        guard let moved else { return "First look this week." }
        if moved == 0 { return "Same place as your last visit." }
        let n = abs(moved)
        return "\(moved > 0 ? "Up" : "Down") \(n) \(n == 1 ? "place" : "places") since your last visit."
    }

    private static func seenKey(_ week: String) -> String { "standings.lastPlace.\(week)" }

    /// Nil when you have no points card this week yet, so the step is passed over.
    static func load() async -> Standings? {
        guard let myID = await SharedChallenges.crewKey() else { return nil }
        let entries = await Rewards.loadCards(crewKey: myID)
        let week = Rewards.weekKey(.now)
        let league = Rewards.league
        let inLeague = entries.filter { $0.card.week == week && $0.card.league == league.rawValue }
        let group = Rewards.group(of: myID, among: Set(inLeague.map(\.id)), week: week)
        let ranked = inLeague.filter { group.contains($0.id) }
            .sorted { $0.card.weekPoints != $1.card.weekPoints ? $0.card.weekPoints > $1.card.weekPoints : $0.name < $1.name }
        guard let index = ranked.firstIndex(where: { $0.id == myID }) else { return nil }
        let place = index + 1
        let defaults = UserDefaults.standard
        let last = defaults.object(forKey: seenKey(week)) as? Int
        defaults.set(place, forKey: seenKey(week))
        let top = ranked.prefix(3).map { e in
            Line(name: e.id == myID ? "You" : (e.name.isEmpty ? "A member" : e.name), points: e.card.weekPoints, isMe: e.id == myID)
        }
        return Standings(league: league.title, place: place, of: ranked.count, points: ranked[index].card.weekPoints,
                         moved: last.map { $0 - place }, top: top)
    }
}

private extension Int {
    /// 1st, 2nd, 3rd, 4th … 11th, 12th, 13th, 21st.
    var ordinalText: String {
        let tens = self % 100
        let suffix = (11...13).contains(tens) ? "th" : (self % 10 == 1 ? "st" : self % 10 == 2 ? "nd" : self % 10 == 3 ? "rd" : "th")
        return "\(self)\(suffix)"
    }
}

/// Where a user stopped in an All users survey with End / Come back later, kept on this device.
/// REM: the next day's logon picks up at that question; finished, it's cleared.
enum SurveyPlace {
    private static func key(_ id: UUID) -> String { "surveyPlace-\(id.uuidString)" }
    static func get(_ id: UUID) -> UUID? { UserDefaults.standard.string(forKey: key(id)).flatMap(UUID.init(uuidString:)) }
    static func set(_ place: UUID?, for id: UUID) { UserDefaults.standard.set(place?.uuidString, forKey: key(id)) }
}


/// Logon → One-Liners: the network's newest lines, and room for one of your own (optional).
private struct OneLinersPage<Continue: View>: View {
    @EnvironmentObject private var session: Session
    @State var lines: [Linchpin.OneLiner]
    @ViewBuilder var continueButton: Continue
    @State private var draft = ""
    @State private var sent = false
    @State private var reported: Set<String> = []
    @State private var working = false
    @State private var problem: String?

    var body: some View {
        MenuFrame(page: "One-Liners") {
            Section {
                if lines.isEmpty { EmptyLine("No one-liners this week. Be the first.", icon: "text.quote") }
                ForEach(lines.filter { !Board.takenDown.contains($0.id) }) { line in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(line.text).font(AppFont.body)
                        HStack {
                            Text("\(line.handle) · \(line.board)").font(AppFont.body).foregroundStyle(.secondary)
                            Spacer()
                            if reported.contains(line.id) {
                                Text("Reported").font(AppFont.body).foregroundStyle(.secondary)
                            } else {
                                Button { Task { await report(line) } } label: {
                                    Label("Report", systemImage: "flag").font(AppFont.body)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
            } header: {
                Text("From crew members on every Legend System").font(AppFont.body)
            }
            #if !os(tvOS)
            if !sent {
                Section {
                    // REM: his feedback, build 68 on the Mac: "the 'add my one liner' isnt letting my type it makes the bonk
                    // noise when i type a key". On the Mac the field had no border and its prompt read as a label, while
                    // the grayed-out Add button looked like the box. The field now has a visible border and its own label
                    // hidden, and the button looks like a button.
                    TextField("One-liner", text: $draft, prompt: Text("Type your one-liner here"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .font(AppFont.body)
                        .onChange(of: draft) { _, now in if now.count > 80 { draft = String(now.prefix(80)) } }
                    Button { Task { await add() } } label: {
                        HStack { Text("Add My One-Liner").font(AppFont.bodyBold); if working { ProgressView() } }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(ButtonBlue.filled)
                    .disabled(working || draft.trimmingCharacters(in: .whitespaces).isEmpty)
                } header: {
                    Text("Say something in one line").font(AppFont.body)
                } footer: {
                    Text("Up to 80 characters. Crew members on every Legend System will see it, with your crew member name and this crew's name.")
                        .font(AppFont.finePrint).fixedSize(horizontal: false, vertical: true)
                }
            }
            #endif
            if let problem { Section { Text(problem).font(AppFont.body).foregroundStyle(.red) } }
            Section { continueButton }
        }
    }

    /// A complaint to this board's moderators. REM: his word, 2026-11-02: "by complaint of a user".
    private func report(_ line: Linchpin.OneLiner) async {
        guard let key = session.myKey else { return }
        do {
            try await Board.complain(target: line.id, what: "One-liner by \(line.handle) · \(line.board)", excerpt: line.text,
                                     reason: "Reported from the logon one-liners", myKey: key)
            reported.insert(line.id)
            session.log("%UN reported \(line.handle)'s one-liner: \"\(line.text)\"")
        } catch {
            problem = Board.explain(error)
        }
    }

    private func add() async {
        guard let me = session.me else { return }
        working = true; problem = nil
        do {
            try await Linchpin.addOneLiner(draft.trimmingCharacters(in: .whitespaces), handle: me.handle, board: System.name)
            session.log("%UN added a one-liner: \"\(draft.trimmingCharacters(in: .whitespaces))\"")
            lines = (try? await Linchpin.oneLiners()) ?? lines
            sent = true
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }
}
