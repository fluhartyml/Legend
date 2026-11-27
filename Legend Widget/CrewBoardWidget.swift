//
//  CrewBoardWidget.swift
//  Legend Widget
//
//  The Home Screen (and Mac desktop) crew board: today's board for a challenge you're on, what everyone has to go, + buttons
//  that log reps, and a tap that opens the challenge.
//
//  REM: amber A-233 (Rep Crew 76380a6 + 1cf83bb), his yes 2026-11-13 18:4x to a widget target and an App Group. Rep Crew's
//  REM: features merge into Legend, "legend bbs is the tie breaker", so where the two differ Legend's way wins: Legend's
//  REM: words ("board", "Crew Board"), Legend's board rules (SharedChallenges.standings: a member's record counts only if
//  REM: they made it; the leader's ban shows as "Disqualified"), and Legend's 18 pt type that follows the text-size setting.
//  REM: Check boards when you edit the widget; the arrow steps through them. Each row says what that person has to go today,
//  REM: the same words as the board in the app (SharedBoard.swift), ordered by today's reps with no place labels — his rule:
//  REM: "i would imply the ranking and not be explicit."
//  REM: The system decides how often a widget refreshes (about every 15–30 minutes), so other people's numbers can lag;
//  REM: yours is right as soon as the app saves it or you tap +.
//  REM: Not on Apple TV: tvOS has no widgets.
//

import AppIntents
import CloudKit
import SwiftUI
import WidgetKit

@main
struct LegendWidgets: WidgetBundle {
    var body: some Widget { CrewBoardWidget() }
}

struct CrewBoardWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetBoardStore.kind, intent: PickBoardsIntent.self, provider: BoardProvider()) {
            BoardWidgetView(entry: $0)
        }
        .configurationDisplayName("Crew Board")
        .description("Today's board for your challenges and what everyone has to go. Choose which boards it shows.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Choosing boards

struct BoardEntity: AppEntity {
    var id: String
    var title: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Board"
    static var defaultQuery = BoardQuery()
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }
}

struct BoardQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [BoardEntity] {
        all().filter { identifiers.contains($0.id) }
    }
    func suggestedEntities() async throws -> [BoardEntity] { all() }
    func defaultResult() async -> BoardEntity? { all().first }

    /// The challenges running today, as the app last saved them.
    private func all() -> [BoardEntity] {
        WidgetBoardStore.load().map { BoardEntity(id: $0.id, title: $0.title) }
    }
}

struct PickBoardsIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Choose Boards"
    static var description = IntentDescription("Check the boards this widget shows. The arrow steps through them.")

    @Parameter(title: "Boards")
    var boards: [BoardEntity]?
}

/// The arrow: shows the next checked board.
struct NextBoardIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Board"
    static var isDiscoverable = false

    @Parameter(title: "Checked")
    var checked: [String]

    init() { checked = [] }
    init(checked: [String]) { self.checked = checked }

    func perform() async throws -> some IntentResult {
        WidgetBoardStore.setIndex(WidgetBoardStore.index(for: checked) + 1, for: checked)
        return .result()
    }
}

/// A + button: logs reps on one exercise, sends your new total to the board, and tells the app.
struct LogRepsIntent: AppIntent {
    static var title: LocalizedStringResource = "Log Reps"
    static var isDiscoverable = false

    @Parameter(title: "Challenge") var crewID: String
    @Parameter(title: "Exercise") var goalOrder: Int
    @Parameter(title: "Exercise name") var goalName: String
    @Parameter(title: "Count") var count: Int

    init() { crewID = ""; goalOrder = 0; goalName = ""; count = 0 }
    init(crewID: String, goal: WidgetBoard.Goal) {
        self.crewID = crewID
        goalOrder = goal.order
        goalName = goal.name
        count = goal.quickAdd
    }

    func perform() async throws -> some IntentResult {
        guard count > 0 else { return .result() }
        WidgetBoardStore.addTap(WidgetTap(crewID: crewID, goalOrder: goalOrder, goalName: goalName, count: count))
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(WidgetBoardStore.tapNotification as CFString), nil, nil, true)
        if let board = WidgetBoardStore.load().first(where: { $0.id == crewID }) { await postProgress(board) }
        return .result()
    }

    /// Today's new total to the board, in the record shape SharedChallenges.postProgress writes. Only the fields this
    /// knows are changed; the app fills in the rest (Health minutes and calories, the "finished today" message) when it
    /// adds the tap as a rep entry (WidgetSync.applyTaps).
    /// REM: amber 217's rule in the app, "never post lower than the board already has": if the record holds more reps
    /// REM: than this widget knows of (another of your devices logged them), it's left alone.
    private func postProgress(_ board: WidgetBoard) async {
        guard let day = board.dayNumber(), !board.me.id.isEmpty else { return }
        let me = board.withTaps(WidgetBoardStore.taps()).me
        let db = CKContainer(identifier: WidgetBoardStore.crewContainerID).publicCloudDatabase
        let id = CKRecord.ID(recordName: "\(crewID).\(board.me.id).\(day)")
        let record = (try? await db.record(for: id)) ?? CKRecord(recordType: LegendTypes.progress, recordID: id)
        if let posted = record["reps"] as? Int, posted > me.reps { return }
        if record["memberID"] == nil {
            record["crewID"] = crewID
            record["memberID"] = board.me.id
            record["name"] = WidgetBoardStore.myName
            record["dayNumber"] = day
        }
        record["reps"] = me.reps
        record["complete"] = me.complete ? 1 : 0
        _ = try? await db.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }
}

// MARK: - Timeline

struct BoardEntry: TimelineEntry {
    let date: Date
    var board: WidgetBoard?
    var rows: [WidgetBoard.Row] = []
    /// The checked boards' IDs, for the arrow; one or none hides it.
    var checked: [String] = []
}

struct BoardProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> BoardEntry {
        let me = WidgetBoard.Row(id: "me", name: "You", reps: 60, complete: false)
        let board = WidgetBoard(id: "sample", title: "100 Push-ups a Day", startDate: .now, days: 30, unit: "reps",
                                dailyTotal: 100, me: me)
        return BoardEntry(date: .now, board: board,
                          rows: [.init(id: "a", name: "Crew member", reps: 100, complete: true), me])
    }

    func snapshot(for configuration: PickBoardsIntent, in context: Context) async -> BoardEntry {
        await entry(for: configuration, fetch: !context.isPreview)
    }

    func timeline(for configuration: PickBoardsIntent, in context: Context) async -> Timeline<BoardEntry> {
        let entry = await entry(for: configuration, fetch: true)
        // Fresh every 15 minutes, and at midnight, when every board starts the new day at zero.
        let midnight = Calendar.current.startOfDay(for: .now.addingTimeInterval(86_400))
        return Timeline(entries: [entry], policy: .after(min(.now.addingTimeInterval(15 * 60), midnight)))
    }

    private func entry(for configuration: PickBoardsIntent, fetch: Bool) async -> BoardEntry {
        let all = WidgetBoardStore.load().filter { $0.dayNumber() != nil }
        // Nothing checked yet shows the first board, so a new widget isn't blank.
        var boards = (configuration.boards ?? []).compactMap { picked in all.first { $0.id == picked.id } }
        if boards.isEmpty { boards = Array(all.prefix(1)) }
        guard !boards.isEmpty else { return BoardEntry(date: .now) }
        let checked = boards.map(\.id)
        let board = boards[WidgetBoardStore.index(for: checked) % boards.count]
        return BoardEntry(date: .now, board: board, rows: await rows(for: board, fetch: fetch), checked: checked)
    }

    /// The app's last copy of the board, freshened from the crew's iCloud space, with your row from the app.
    private func rows(for board: WidgetBoard, fetch: Bool) async -> [WidgetBoard.Row] {
        guard let day = board.dayNumber() else { return [] }
        var byID: [String: WidgetBoard.Row] = [:]
        for row in board.others {
            // A board saved on an earlier day keeps its people (the leader and everyone who joined), at zero.
            byID[row.id] = board.othersDay == day ? row : .init(id: row.id, name: row.name, reps: 0, complete: false)
        }
        if fetch {
            let db = CKContainer(identifier: WidgetBoardStore.crewContainerID).publicCloudDatabase
            let query = CKQuery(recordType: LegendTypes.progress,
                                predicate: NSPredicate(format: "crewID == %@ AND dayNumber == %d", board.id, day))
            if let (results, _) = try? await db.records(matching: query, desiredKeys: ["memberID", "name", "reps", "complete"],
                                                        resultsLimit: 400) {
                for record in results.compactMap({ try? $0.1.get() }) {
                    // REM: as SharedChallenges.standings: a row counts only when its member made the record.
                    guard let id = record["memberID"] as? String, creator(of: record, myKey: board.me.id) == id else { continue }
                    var row = byID[id] ?? .init(id: id, name: "", reps: 0, complete: false)
                    if let name = record["name"] as? String, !name.isEmpty { row.name = name }
                    row.reps = record["reps"] as? Int ?? 0
                    row.complete = (record["complete"] as? Int ?? 0) == 1
                    byID[id] = row
                }
            }
        }
        byID[board.me.id] = nil
        for id in board.disqualified where byID[id] != nil { byID[id]?.name = "Disqualified" }   // amber 267
        var me = board.withTaps(WidgetBoardStore.taps()).me
        me.name = "You"
        return (byID.values.map { row in
            var row = row
            if row.name.isEmpty { row.name = "A member" }   // the app board's word for a member with no handle
            return row
        } + [me])
        .sorted { $0.reps != $1.reps ? $0.reps > $1.reps : $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// CloudKit names your own records' creator "__defaultOwner__" instead of your key (SharedChallenges.creator).
    private func creator(of record: CKRecord, myKey: String) -> String? {
        guard let name = record.creatorUserRecordID?.recordName else { return nil }
        return name == CKCurrentUserDefaultName ? myKey : name
    }
}

// MARK: - Views

/// REM: his house rule, AppFont.swift: 18 pt is the floor and the text-size setting wins. AppFont lives in the app target,
/// REM: so the widget carries the same two faces, built the same way (".AppleSystemUIFont" so it stays San Francisco).
private enum WidgetFont {
    private static let sf = ".AppleSystemUIFont"
    static let body = Font.custom(sf, size: 18, relativeTo: .body)
    static let bodyBold = Font.custom(sf, size: 18, relativeTo: .body).weight(.semibold)
}

struct BoardWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: BoardEntry

    var body: some View {
        Group {
            if let board = entry.board {
                content(board)
            } else {
                Text("A challenge you're on today shows its board here.").font(WidgetFont.body)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private func content(_ board: WidgetBoard) -> some View {
        let buttons = buttons(board)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(board.title).font(WidgetFont.bodyBold).lineLimit(1)
                Spacer(minLength: 0)
                if entry.checked.count > 1 {
                    Button(intent: NextBoardIntent(checked: entry.checked)) {
                        Image(systemName: "chevron.right.circle.fill").font(.system(size: 24))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Next board")
                }
            }
            ForEach(entry.rows.prefix(limit - (buttons.isEmpty ? 0 : 1))) { row in
                let face = row.id == board.me.id ? WidgetFont.bodyBold : WidgetFont.body
                if family == .systemSmall {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(row.name).font(face).lineLimit(1)
                        Text(toGo(row, board)).font(WidgetFont.body).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .accessibilityElement(children: .combine)
                } else {
                    HStack {
                        Text(row.name).font(face).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(toGo(row, board)).font(WidgetFont.body).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Spacer(minLength: 0)
            if !buttons.isEmpty {
                HStack(spacing: 6) {
                    ForEach(buttons, id: \.order) { goal in
                        Button(intent: LogRepsIntent(crewID: board.id, goal: goal)) {
                            Text(family == .systemSmall ? goal.shortLabel : goal.quickLabel)
                                .font(WidgetFont.bodyBold).lineLimit(1)
                                .frame(maxWidth: .infinity)
                        }
                        .tint(.orange)
                        .accessibilityLabel(goal.addLabel)
                        .accessibilityHint(goal.name)
                    }
                }
            }
        }
        // REM: Rep Crew's ask, 2026-10-29: tap the widget to open the app — straight to this challenge, ready to log.
        .widgetURL(WidgetBoardStore.challengeURL(board.id))
    }

    /// + buttons for exercises not yet met today: one on the small widget, up to two otherwise.
    /// REM: "I didn't eat…" goals need the box (what you didn't eat, FoodLog.swift), so they have no + (quickAdd 0).
    private func buttons(_ board: WidgetBoard) -> [WidgetBoard.Goal] {
        let open = board.withTaps(WidgetBoardStore.taps()).goals.filter { !$0.met && $0.quickAdd > 0 }
        return Array(open.prefix(family == .systemSmall ? 1 : 2))
    }

    private var limit: Int {
        switch family {
        case .systemSmall: 2
        case .systemLarge: 8
        default: 3
        }
    }

    /// "30 reps to go", "Goal met", or today's count when the exercises count in different units — the board's words
    /// (SharedBoard.swift: someone over on one exercise but short on another reads "Not done yet").
    private func toGo(_ row: WidgetBoard.Row, _ board: WidgetBoard) -> String {
        if row.complete { return "Goal met" }
        guard let target = board.dailyTotal, target > 0 else { return "\(row.reps.formatted()) today" }
        let left = target - row.reps
        return left > 0 ? "\(label(left, board.unit)) to go" : "Not done yet"
    }

    /// As ExerciseUnit.label in the app (that file is app-only): miles are stored in tenths.
    private func label(_ count: Int, _ unit: String) -> String {
        let word = unit.isEmpty ? "reps" : unit
        let scale = word == "miles" ? 10 : 1
        let amount = scale > 1 ? (Double(count) / Double(scale)).formatted(.number.precision(.fractionLength(0...1))) : count.formatted()
        return "\(amount) \(count == scale ? String(word.dropLast()) : word)"
    }
}
