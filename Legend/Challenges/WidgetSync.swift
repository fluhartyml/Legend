//
//  WidgetSync.swift
//  Legend
//
//  Keeps the Home Screen widget's copy of your boards (Legend Shared/WidgetBoard.swift) current, adds its + taps to your
//  challenges as rep entries, and opens the challenge a widget was tapped on.
//
//  REM: amber A-233 (Rep Crew 76380a6 + 1cf83bb's WidgetSync.swift), his yes 2026-11-13 18:4x. Rep Crew's features merge
//  REM: into Legend, "legend bbs is the tie breaker", so this works on Legend's own Challenge / ExerciseGoal / RepEntry and
//  REM: posts through Legend's own SharedChallenges.postProgress: no second copy of any model.
//  REM: Your row is written whenever your reps change; everyone else's whenever a board on screen loads them
//  REM: (SharedBoard.swift). The widget is told to redraw only when something actually changed.
//  REM: Not on Apple TV: tvOS has no widgets.
//

#if !os(tvOS)
import SwiftData
import SwiftUI
import WidgetKit

enum WidgetSync {
    /// Every running challenge with a board (the same ones as Crew Boards, ChallengeBoards.swift), with your row from here.
    @MainActor
    static func save(_ challenges: [Challenge], handle: String) {
        let old = Dictionary(WidgetBoardStore.load().map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let myID = UserDefaults.standard.string(forKey: "crewKey") ?? ""
        let boards = challenges.filter(\.isActive).compactMap { challenge -> WidgetBoard? in
            guard let shared = challenge.sharedListing else { return nil }
            let reps = challenge.allGoals.reduce(0) { $0 + $1.total(on: .now) }
            var board = WidgetBoard(id: challenge.crewID, title: challenge.title, startDate: challenge.startDate,
                                    days: challenge.days, unit: shared.sharedUnit.rawValue, dailyTotal: shared.dailyTotal,
                                    me: .init(id: myID, name: "You", reps: reps, complete: challenge.isComplete(on: .now)))
            board.meDay = challenge.dayNumber() ?? 0
            board.goals = challenge.sortedGoals.map { goal in
                // REM: the biggest of the exercise's own quick-add buttons (ExerciseUnit.quickAdds), as Rep Crew's widget.
                // REM: "I didn't eat…" goals need the box (what you didn't eat), so the widget gets no + for them.
                let add = goal.unit.logsFood ? 0 : (goal.unit.quickAdds.last ?? 10)
                return .init(order: goal.order, name: goal.name, target: goal.dailyTarget, today: goal.total(on: .now),
                             byHealth: goal.checkedByHealth(on: .now), quickAdd: add,
                             quickLabel: "+" + (goal.unit == .reps ? "\(add) \(goal.name.lowercased())" : goal.unit.label(add)),
                             shortLabel: "+\(goal.unit.amount(add))",
                             addLabel: "Add \(goal.unit.label(add))")
            }
            if let previous = old[challenge.crewID] {
                board.others = previous.others
                board.othersDay = previous.othersDay
                board.disqualified = previous.disqualified
            }
            return board
        }
        WidgetBoardStore.myName = handle
        if WidgetBoardStore.save(boards) { WidgetCenter.shared.reloadTimelines(ofKind: WidgetBoardStore.kind) }
    }

    /// Adds every + tap waiting from the widget to its challenge, as an ordinary rep entry, then clears it and sends the
    /// new total to the board the app's way (Health minutes and calories, and the "finished today" message, amber 279).
    /// A tap whose challenge is gone from this device is dropped after a week.
    @MainActor
    static func applyTaps(_ challenges: [Challenge], context: ModelContext, handle: String) async {
        let taps = WidgetBoardStore.taps()
        guard !taps.isEmpty else { return }
        var done: Set<UUID> = []
        var touched: [Challenge] = []
        for tap in taps {
            let challenge = challenges.first { $0.crewID == tap.crewID }
            let goals = challenge?.sortedGoals ?? []
            guard let challenge, let goal = goals.first(where: { $0.order == tap.goalOrder && $0.name == tap.goalName })
                    ?? goals.first(where: { $0.order == tap.goalOrder }) else {
                if tap.at < .now.addingTimeInterval(-7 * 86_400) { done.insert(tap.id) }
                continue
            }
            let entry = RepEntry(count: tap.count, loggedAt: tap.at)
            entry.goal = goal
            context.insert(entry)
            done.insert(tap.id)
            if !touched.contains(where: { $0 === challenge }) { touched.append(challenge) }
        }
        guard !done.isEmpty else { return }
        try? context.save()
        WidgetBoardStore.removeTaps(done)
        save(challenges, handle: handle)
        guard let key = await SharedChallenges.crewKey() else { return }
        for challenge in touched where challenge.isActive {
            await SharedChallenges.postProgress(challenge, crewKey: key, handle: handle)
        }
    }

    /// The widget's nudge after a + tap reaches the app as `widgetTapped`, if it's running.
    static func listen() {
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in
            DispatchQueue.main.async { NotificationCenter.default.post(name: .widgetTapped, object: nil) }
        }, WidgetBoardStore.tapNotification as CFString, nil, .deliverImmediately)
    }

    /// A board just loaded from iCloud (SharedBoardScreen): everyone's reps for `day`.
    @MainActor
    static func saveOthers(crewID: String, day: Int, standings: [Standing]) {
        var boards = WidgetBoardStore.load()
        guard let i = boards.firstIndex(where: { $0.id == crewID }) else { return }
        let myID = boards[i].me.id
        boards[i].others = standings.filter { $0.id != myID }
            .map { .init(id: $0.id, name: $0.name, reps: $0.reps, complete: $0.complete) }
        boards[i].othersDay = day
        boards[i].disqualified = Set(standings.filter(\.disqualified).map(\.id))
        if WidgetBoardStore.save(boards) { WidgetCenter.shared.reloadTimelines(ofKind: WidgetBoardStore.kind) }
    }
}

extension Notification.Name {
    static let widgetTapped = Notification.Name("widgetTapped")
}

/// The challenge a widget tap asked for, held until the five tabs are on screen (the logon sequence may come first).
@MainActor
final class WidgetLink: ObservableObject {
    static let shared = WidgetLink()
    @Published var crewID: String?

    func open(_ url: URL) {
        if let id = WidgetBoardStore.crewID(in: url) { crewID = id }
    }
}

/// On the five tabs (RootTabs.swift): keeps the widget current, adds its + taps, and opens the challenge it was tapped on.
struct WidgetSyncer: ViewModifier {
    @Query private var challenges: [Challenge]
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var session: Session
    @ObservedObject private var link = WidgetLink.shared
    @AppStorage("archivedChallenges") private var archived = ""   // redraws when one is archived (amber 225)
    @State private var opened: Challenge?

    /// Changes whenever a rep is logged, a challenge changes, the day turns, or the app comes back.
    private var signature: String {
        challenges.map { c in
            "\(c.crewID).\(c.title).\(c.isArchived).\(c.allGoals.map { "\($0.name)/\($0.unitName)/\($0.dailyTarget)/\($0.total(on: .now))" })"
        }
        .joined(separator: "|") + ".\(archived).\(Calendar.current.startOfDay(for: .now).timeIntervalSince1970).\(scenePhase == .active)"
    }

    private var handle: String { session.me?.handle ?? "" }

    func body(content: Content) -> some View {
        content
            .task(id: signature) {
                guard scenePhase == .active else { return }
                await WidgetSync.applyTaps(challenges, context: context, handle: handle)   // + taps from the widget first
                WidgetSync.save(challenges, handle: handle)
                #if os(iOS)
                // REM: A-236: the Watch app's list of today's goals changes with the same things (WatchBridge.swift).
                WatchBridge.shared.sendGoals(challenges)
                #endif
            }
            .onReceive(NotificationCenter.default.publisher(for: .widgetTapped)) { _ in
                Task { await WidgetSync.applyTaps(challenges, context: context, handle: handle) }
            }
            .onChange(of: link.crewID, initial: true) { _, crewID in
                guard let crewID else { return }
                link.crewID = nil
                opened = challenges.first { $0.crewID == crewID }
            }
            // REM: Rep Crew pushed the challenge onto its one navigation stack; Legend's five tabs each keep their own stack
            // REM: (RootTabs.swift), so the challenge opens over whichever tab you were on, and Done puts you back there.
            .sheet(item: $opened) { challenge in
                NavigationStack {
                    ChallengeDetail(challenge: challenge)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { opened = nil }.font(AppFont.bodyBold)
                            }
                        }
                }
                .environmentObject(session)
                #if os(macOS)
                .frame(minWidth: 560, minHeight: 640)
                #endif
            }
    }
}
#endif
