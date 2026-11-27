//
//  WatchBridge.swift
//  Legend
//
//  The iPhone side of the Watch app (Legend Watch/). Sends today's goals to the Watch (application context, latest only)
//  and adds each set the Watch sends back (transferUserInfo) to its exercise as an ordinary rep entry. The Watch already
//  saved that set to Health, so nothing is saved twice. Keys match Legend Watch/PhoneLink.swift.
//
//  REM: amber A-236 (Rep Crew 2aceda3's WatchBridge.swift), his yes 2026-11-13 18:5x. Rep Crew's features merge into
//  REM: Legend, "legend bbs is the tie breaker", so this works on Legend's own Challenge / ExerciseGoal / RepEntry and
//  REM: posts through Legend's own SharedChallenges.postProgress, the way the widget's + taps do (WidgetSync.swift).
//  REM: Unlike Rep Crew's, a Watch set keeps when it began (RepEntry.startedAt, as Start Routine does), so Sets by Day
//  REM: shows its length and heart rate (DaySets.swift).
//  REM: iPhone only: iPad, Mac and Apple TV have no paired Watch.
//

#if os(iOS)
import Foundation
import SwiftData
import WatchConnectivity

@MainActor
final class WatchBridge: NSObject, WCSessionDelegate {
    static let shared = WatchBridge()

    /// The last goals sent, kept so a Watch app installed or switched to later still gets them.
    private var lastGoals: [[String: Any]]?

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Today's goals in running challenges. A goal's ID is its SwiftData identifier, so a set from the Watch lands on
    /// exactly that exercise, solo challenges included.
    func sendGoals(_ challenges: [Challenge]) {
        lastGoals = challenges.filter(\.isActive).flatMap { challenge in
            challenge.sortedGoals.compactMap { goal -> [String: Any]? in
                // REM: Rep Crew's rule: "I didn't eat…" goals are logged in the iPhone's box (what you didn't eat), not as a
                // REM: Watch set. Legend's own rule (ExerciseUnit.isTimed, Start Routine) also leaves out water: counted
                // REM: by the glass, never timed, so it isn't a workout.
                guard goal.unit.isTimed, !goal.unit.logsFood, let id = Self.encode(goal.persistentModelID) else { return nil }
                return ["id": id, "challenge": challenge.title, "name": goal.name,
                        "done": goal.total(on: .now), "target": goal.dailyTarget,
                        "unit": goal.unit.rawValue, "scale": goal.unit.scale]
            }
        }
        push()
    }

    private func push() {
        guard let goals = lastGoals, WCSession.isSupported(), WCSession.default.activationState == .activated,
              WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return }
        try? WCSession.default.updateApplicationContext(["goals": goals, "sent": Date.now.timeIntervalSince1970])
    }

    /// One set from the Watch: an ordinary rep entry on its exercise, then the new total to the board and the widget.
    private func logSet(_ info: [String: Any]) async {
        guard let id = (info["goalID"] as? String).flatMap(Self.decode),
              let count = info["reps"] as? Int, count > 0 else { return }
        guard let context = ChallengeStore.container?.mainContext else { return }
        guard let goal = context.model(for: id) as? ExerciseGoal, let challenge = goal.challenge else { return }
        let end = (info["at"] as? TimeInterval).map(Date.init(timeIntervalSince1970:)) ?? .now
        let entry = RepEntry(count: count, loggedAt: end)
        if let start = (info["start"] as? TimeInterval).map(Date.init(timeIntervalSince1970:)), start < end {
            entry.startedAt = start
        }
        entry.goal = goal
        context.insert(entry)
        try? context.save()

        // REM: the crew member name the app last showed (WidgetSync.save keeps it), since a set can arrive while no screen
        // REM: is up. Before the app has shown its tabs once there is no name yet; the board then gets this set the next
        // REM: time the challenge posts (ChallengeDetail), as with any other rep.
        let name = WidgetBoardStore.myName
        let all = (try? context.fetch(FetchDescriptor<Challenge>())) ?? []
        sendGoals(all)
        guard !name.isEmpty else { return }
        WidgetSync.save(all, handle: name)
        if challenge.isActive, let key = await SharedChallenges.crewKey() {
            await SharedChallenges.postProgress(challenge, crewKey: key, handle: name)
        }
    }

    private static func encode(_ id: PersistentIdentifier) -> String? {
        (try? JSONEncoder().encode(id)).map { $0.base64EncodedString() }
    }

    private static func decode(_ text: String) -> PersistentIdentifier? {
        Data(base64Encoded: text).flatMap { try? JSONDecoder().decode(PersistentIdentifier.self, from: $0) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        let info = userInfo
        Task { @MainActor in await self.logSet(info) }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.push() }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.push() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }
}
#endif
