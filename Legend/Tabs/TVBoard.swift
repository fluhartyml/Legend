//
//  TVBoard.swift
//  Legend (Apple TV only)
//
//  The Apple TV board: a read-only scoreboard in three stages — announcements, your week, then each challenge's board.
//  Press the center of the remote to go on; left and right move between boards; Menu steps back a stage.
//
//  REM: blueprint 7.2 (Q7: "Everything from Rep Crew comes over, including ... the Apple TV board (TVBoardView, TVCloud,
//  REM: TVShare)"), his yes 2026-11-27 17:3x: "yes build all seven in legend". Ported from Rep Crew TV/TVBoardView.swift.
//  REM: His Rep Crew design, 2026-10-27: "the announcements then your weekly routine in a flat list then the challenge
//  REM: leader boards. i think there could be a press center button pause between the announcements the weekly routines
//  REM: and then the challenges" · boards: "left and right navigations i would like treating swipe left and swipe right"
//  REM: · announcements: "it should show the last announcement if any and 'no new announcements' so the user knows theres
//  REM: no error like 'this page left blank'" · "the apple tv version of the rep app could be a status or leaderboard that
//  REM: just served information and status".
//  REM: Legend needs no TVCloud or TVShare: Legend runs on Apple TV and your challenges (with their weekdays, amber 224)
//  REM: already reach it through your own iCloud (amber 211), and the boards and messages are the same SharedChallenges
//  REM: reads the phone uses. Nothing here writes. Rep Crew's 🔥 streak isn't on Legend's board rows, so it's left off.
//  REM: tvOS text 29 pt minimum (house rule), set as sizes, as in Rep Crew.
//

#if os(tvOS)
import SwiftData
import SwiftUI

// REM: his "yes fix 1 through 5" 11-28 (HIG survey item 3): Apple's text styles, never a fixed point size, so text follows the user's text-size setting.
private enum TVFont {
    static let title = Font.title.bold()
    static let heading = Font.title3.weight(.semibold)
    static let body = Font.headline.weight(.regular)
    static let small = Font.body
}

private struct TVAnnouncement: Identifiable {
    let id: String
    let senderName: String
    let crewTitle: String
    let text: String
    let sentAt: Date
}

struct TVBoardView: View {
    private enum Stage { case announcements, week, boards }

    @EnvironmentObject private var session: Session
    @Query(sort: \Challenge.startDate, order: .reverse) private var all: [Challenge]
    @State private var stage = Stage.announcements
    @State private var boardIndex = 0
    @State private var standings: [Standing] = []
    @State private var announcements: [TVAnnouncement] = []
    @State private var loaded = false
    /// The new announcements as they were when the board opened, so pressing on marks exactly those seen.
    @State private var shownNew: [TVAnnouncement]?
    @FocusState private var focused: Bool
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var distribution = Distribution.shared

    private var running: [Challenge] { all.filter { !$0.isFinished } }
    /// Boards: challenges with a board (shared) that are on today.
    private var boards: [SharedChallenge] {
        running.filter { $0.hasStarted && $0.dayNumber() != nil }.compactMap(\.sharedListing)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            Group {
                if !loaded {
                    ProgressView("Loading your crew…").font(TVFont.body)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    switch stage {
                    case .announcements: announcementsStage
                    case .week: weekStage
                    case .boards: boardsStage
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // REM: his word 2026-12-15 07:5x: "yes fix the Legend build number everywhere" — App Store copies never show build or commit.
            if !distribution.isAppStore {
                Text("Build \(BuildStamp.number) · \(BuildStamp.commit)").font(TVFont.small).foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.horizontal, 90)
        .padding(.vertical, 60)
        .contentShape(Rectangle())
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onAppear { focused = true }
        .onTapGesture { pressCenter() }
        .onMoveCommand { direction in
            guard stage == .boards, !boards.isEmpty else { return }
            let count = boards.count
            switch direction {
            case .left: boardIndex = (boardIndex - 1 + count) % count
            case .right: boardIndex = (boardIndex + 1) % count
            default: break
            }
        }
        .onExitCommand(perform: stage == .announcements ? nil : { stepBack() })
        .task(id: scenePhase) {
            // Stays on screen like a scoreboard: everything refreshes every minute while it's open.
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                await loadAnnouncements()
                if shownNew == nil { shownNew = Array(newAnnouncements.prefix(4)) }
                loaded = true
                boardIndex = min(boardIndex, max(boards.count - 1, 0))
                await loadBoard()
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .task(id: boardKey) { standings = []; await loadBoard() }
        .accessibilityIdentifier("tvBoard")
    }

    // MARK: Stages

    private var newAnnouncements: [TVAnnouncement] {
        let seen = TVSeen.ids
        return announcements.filter { !seen.contains($0.id) }
    }

    @ViewBuilder private var announcementsStage: some View {
        VStack(alignment: .leading, spacing: 36) {
            Label("Announcements", systemImage: "megaphone.fill").font(TVFont.title)
            let fresh = shownNew ?? []
            if fresh.isEmpty {
                Text("No new announcements").font(TVFont.heading)
                if let last = announcements.first {
                    Text("The last one:").font(TVFont.small).foregroundStyle(.secondary)
                    announcement(last)
                } else {
                    Text("Your crews haven't posted one yet.").font(TVFont.body).foregroundStyle(.secondary)
                }
            } else {
                ForEach(fresh) { announcement($0) }
                let more = newAnnouncements.count - fresh.count
                if more > 0 {
                    Text("\(more) more new in Comms → Inbox.").font(TVFont.small).foregroundStyle(.secondary)
                }
            }
            Spacer()
            hint("Press the center of the remote for your week")
        }
    }

    private func announcement(_ item: TVAnnouncement) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(item.senderName) · \(item.crewTitle) · \(item.sentAt.formatted(.relative(presentation: .named)))")
                .font(TVFont.small).foregroundStyle(.secondary)
            Text(item.text).font(TVFont.body).lineLimit(3)
        }
    }

    @ViewBuilder private var weekStage: some View {
        VStack(alignment: .leading, spacing: 28) {
            Label("Your Week", systemImage: "calendar").font(TVFont.title)
            if running.isEmpty {
                Text("No challenges on your week.").font(TVFont.body)
            } else {
                weekList
            }
            Spacer()
            hint("Press the center of the remote for the challenge boards")
        }
    }

    /// Sunday to Saturday, one line each. A challenge with no weekdays picked counts every day, so it gets its own line.
    @ViewBuilder private var weekList: some View {
        let everyDay = running.filter { $0.scheduledWeekdays.isEmpty }
        let today = Calendar.current.component(.weekday, from: .now)
        VStack(alignment: .leading, spacing: 14) {
            if !everyDay.isEmpty {
                weekRow("Every day", names: everyDay.map(\.title), isToday: false)
            }
            ForEach(1...7, id: \.self) { day in
                let names = running.filter { $0.scheduledWeekdays.contains(day) }.map(\.title)
                weekRow(Calendar.current.weekdaySymbols[day - 1],
                        names: names.isEmpty && everyDay.isEmpty ? ["Rest day"] : names, isToday: day == today)
            }
        }
    }

    private func weekRow(_ day: String, names: [String], isToday: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 30) {
            Text(isToday ? "\(day) · today" : day).font(TVFont.body.weight(isToday ? .bold : .regular))
                .frame(width: 420, alignment: .leading)
            Text(names.isEmpty ? "—" : names.joined(separator: ", ")).font(TVFont.body)
                .foregroundStyle(names == ["Rest day"] ? .secondary : .primary)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 20)
        .background(isToday ? Color.accentColor.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private var boardsStage: some View {
        if boards.isEmpty {
            VStack(spacing: 24) {
                Image(systemName: "figure.strengthtraining.traditional").font(.largeTitle).imageScale(.large)
                Text("No challenges are on today.").font(TVFont.body)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let challenge = boards[min(boardIndex, boards.count - 1)]
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .firstTextBaseline) {
                    Text(challenge.title).font(TVFont.title).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer()
                    Text(challenge.status).font(TVFont.heading)
                }
                Text(challenge.goalsText).font(TVFont.small).foregroundStyle(.secondary)
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(standings) { standingRow($0) }
                }
                Spacer()
                if boards.count > 1 {
                    HStack(spacing: 18) {
                        Image(systemName: "chevron.left")
                        Text("\(boardIndex + 1) of \(boards.count)")
                        Image(systemName: "chevron.right")
                    }
                    .font(TVFont.small).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    /// No place numbers — his word, "i would imply the ranking and not be explicit".
    private func standingRow(_ row: Standing) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 28) {
            Image(systemName: row.complete ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(row.complete ? .green : .secondary)
            Text(row.name.isEmpty ? "A member" : row.name).frame(width: 520, alignment: .leading).lineLimit(1)
            if row.disqualified {
                Text("Disqualified").foregroundStyle(.secondary)
            } else {
                Text("\(row.reps.formatted()) reps").frame(width: 300, alignment: .trailing).monospacedDigit()
                if row.minutes > 0 || row.calories > 0 {
                    Text("\(row.minutes) min · \(row.calories) cal").font(TVFont.small).foregroundStyle(.secondary)
                }
            }
        }
        .font(TVFont.body)
        .accessibilityElement(children: .combine)
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(TVFont.small).foregroundStyle(.secondary).frame(maxWidth: .infinity)
    }

    // MARK: Remote

    private func pressCenter() {
        switch stage {
        case .announcements:
            TVSeen.add((shownNew ?? []).map(\.id))
            stage = .week
        case .week:
            stage = .boards
        case .boards:
            break
        }
    }

    private func stepBack() {
        switch stage {
        case .boards: stage = .week
        case .week: stage = .announcements
        case .announcements: break
        }
    }

    // MARK: Reading

    private var boardKey: String {
        guard stage == .boards, boardIndex < boards.count else { return "" }
        return boards[boardIndex].id
    }

    private func loadBoard() async {
        guard stage == .boards, boardIndex < boards.count, let key = await SharedChallenges.crewKey() else { return }
        let challenge = boards[boardIndex]
        guard let day = challenge.dayNumber else { return }
        let rows = await SharedChallenges.standings(challenge, day: day, crewKey: key)
        if boardKey == challenge.id { standings = rows }
    }

    /// Announcements on your running challenges, plus a coach's to all crews (checklist #62), newest first. Not yours.
    private func loadAnnouncements() async {
        guard let key = await SharedChallenges.crewKey() else { return }
        var out: [TVAnnouncement] = []
        for challenge in running where !challenge.crewID.isEmpty {
            let messages = await SharedChallenges.crewMessages(crewID: challenge.crewID, leaderID: challenge.leaderID, crewKey: key)
            for message in messages where (message.kind == .announcement || message.kind == .announcementOneWay) && message.senderID != key {
                out.append(TVAnnouncement(id: message.id, senderName: message.senderName, crewTitle: challenge.title,
                                          text: message.text, sentAt: message.sentAt))
            }
        }
        let officers = session.system.map { Set([$0.sysop] + $0.coSysops) } ?? AllCrews.officers
        for message in await SharedChallenges.allCrewsMessages(officers: officers, crewKey: key) where message.senderID != key {
            out.append(TVAnnouncement(id: message.id, senderName: message.senderName, crewTitle: "All crews",
                                      text: message.text, sentAt: message.sentAt))
        }
        announcements = out.sorted { $0.sentAt > $1.sentAt }
    }
}

/// Announcements this Apple TV user has already been shown. Each person on the Apple TV keeps their own.
enum TVSeen {
    private static let key = "legend-tv-seen-announcements"
    static var ids: Set<String> { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
    static func add(_ new: [String]) {
        guard !new.isEmpty else { return }
        // Keeps the newest 500 so the list can't grow forever.
        let all = (UserDefaults.standard.stringArray(forKey: key) ?? []) + new.filter { !ids.contains($0) }
        UserDefaults.standard.set(Array(all.suffix(500)), forKey: key)
    }
}
#endif
