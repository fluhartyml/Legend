//
//  Inbox.swift
//  Legend
//
//  Comms → Inbox: crew replies and announcements, answers to your join requests, requests to join challenges you lead,
//  and (for the Sysop) applications waiting — one list, newest first. Not seen yet = a dot, and a count on the Comms tab.
//
//  REM: amber 274 (checklist #64, Rep Crew b06157c, 41fe5b8, 0956c57). Settled 2026-11-08: Rep Crew's features merge into
//  REM: Legend. Built from records that already exist (Rep Crew's CrewMessage and JoinRequest, Legend's callers), so no
//  REM: iCloud schema change. What's been seen is remembered on this device. Legend's own Messages (amber 100) keep their
//  REM: own screen beside it (the tie breaker). Rep Crew's invites aren't records in Legend (Invite One Person goes by
//  REM: Messages), so there's nothing to list for them.
//  REM: amber 275 (Rep Crew 130d486): a message someone sends you lands here too, and opens your conversation with them.
//  REM: Legend's Messages screen keeps the whole thread; this is the arrival. Hidden (blocked) people are left out.
//  REM: amber 300 (Rep Crew 2041330, his report on Rep Crew 168: "When I click on the welcome letter from James to read
//  REM: more, it takes me to his account. I can't read the rest of the letter."). Legend never had that bug (a message
//  REM: opens its conversation), but letters, replies and announcements couldn't be opened. Now the row shows 3 lines
//  REM: and tapping opens the whole letter: title, date, every line, selectable. Rep Crew's "From <name>" profile button
//  REM: waits for the move back: these senders are Rep Crew IDs with no Legend profile to open (no ID link = schema).

import CloudKit
import SwiftData
import SwiftUI

struct InboxItem: Identifiable, Equatable {
    enum Kind { case reply, announcement, joinAnswer, joinRequest, application, message }
    let id: String
    let kind: Kind
    let title: String
    let detail: String
    let date: Date?
    /// A message's sender (amber 275): the row opens your conversation with them.
    var personKey: String = ""

    var icon: String {
        switch kind {
        case .reply: return "arrowshape.turn.up.left.fill"
        case .announcement: return "megaphone.fill"
        case .joinAnswer: return "checkmark.seal.fill"
        case .joinRequest: return "hand.raised.fill"
        case .application: return "person.badge.clock.fill"
        case .message: return "bubble.left.fill"
        }
    }
}

@MainActor
final class InboxStore: ObservableObject {
    static let shared = InboxStore()
    @Published private(set) var items: [InboxItem] = []
    @Published private(set) var unread = 0
    /// Members by key, and the messages a message row opens into (amber 275).
    @Published private(set) var callers: [String: Caller] = [:]
    let messages = MessageCenter()
    private static let seenKey = "legend-inbox-seen"

    private var seen: Set<String> {
        Set((UserDefaults.standard.string(forKey: Self.seenKey) ?? "").split(separator: "\n").map(String.init))
    }

    func isNew(_ item: InboxItem) -> Bool { !seen.contains(item.id) }

    /// Everything opened now counts as seen next time.
    func markAllSeen() {
        UserDefaults.standard.set(seen.union(items.map(\.id)).sorted().joined(separator: "\n"), forKey: Self.seenKey)
        unread = 0
    }

    func refresh(_ session: Session) async {
        var found: [InboxItem] = []
        if let crewKey = await SharedChallenges.crewKey() {
            found += await crewItems(crewKey: crewKey, handle: session.me?.handle ?? "")
        }
        if let all = try? await Board.allCallers() {
            callers = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        }
        if let me = session.myKey {
            await messages.load(myKey: me)
            for (person, lines) in messages.byPerson where !session.hidden.contains(person) {
                let name = callers[person]?.handle ?? "Someone"
                for line in lines where !line.fromMe {
                    found.append(InboxItem(id: "note-\(line.id)", kind: .message, title: "Message from \(name)",
                                           detail: line.text, date: line.sent, personKey: person))
                }
            }
        }
        if session.isSysop, let me = session.myKey, case let others = callers.values.filter({ $0.id != me }), !others.isEmpty,
           let done = try? await Board.validated(others.map(\.id), sysop: me, myKey: me) {
            for caller in others where !done.contains(caller.id) {
                found.append(InboxItem(id: "application-\(caller.id)", kind: .application, title: "\(caller.handle) applied",
                                       detail: "Waiting for you in Validation.", date: caller.applied))
            }
        }
        items = found.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        let seen = seen
        unread = items.filter { !seen.contains($0.id) }.count
    }

    private func crewItems(crewKey: String, handle: String) async -> [InboxItem] {
        var out: [InboxItem] = []
        let space = SharedChallenges.space
        // Replies to you, and answers to your join requests.
        let toMe = CKQuery(recordType: "CrewMessage", predicate: NSPredicate(format: "toID == %@", crewKey))
        if let (results, _) = try? await space.records(matching: toMe, resultsLimit: 100) {
            for case let (id, .success(record)) in results {
                guard let sender = record["senderID"] as? String, SharedChallenges.creator(of: record, crewKey: crewKey) == sender
                else { continue }
                let kind = record["kind"] as? String
                guard kind == CrewMessage.Kind.reply.rawValue || kind == "welcome" else { continue }
                out.append(InboxItem(id: id.recordName, kind: kind == "welcome" ? .joinAnswer : .reply,
                                     title: record["title"] as? String ?? (record["senderName"] as? String ?? ""),
                                     detail: record["text"] as? String ?? "",
                                     date: record["sentAt"] as? Date ?? record.creationDate))
            }
        }
        // Your challenges: their announcements, and requests to join the ones you lead.
        let challenges = (try? ChallengeStore.container.mainContext.fetch(FetchDescriptor<Challenge>())) ?? []
        for challenge in challenges where !challenge.crewID.isEmpty && !challenge.isFinished {
            let messages = await SharedChallenges.crewMessages(crewID: challenge.crewID, leaderID: challenge.leaderID, crewKey: crewKey)
            for message in messages where (message.kind == .announcement || message.kind == .announcementOneWay) && message.senderID != crewKey {
                out.append(InboxItem(id: message.id, kind: .announcement, title: "📣 \(message.senderName) · \(challenge.title)",
                                     detail: message.text, date: message.sentAt))
            }
            if challenge.leaderID == crewKey {
                for request in await SharedChallenges.joinRequests(crewID: challenge.crewID, crewKey: crewKey) {
                    out.append(InboxItem(id: request.id, kind: .joinRequest, title: "\(request.name) asked to join",
                                         detail: "\(challenge.title): answer on its page in Challenges.", date: nil))
                }
            }
        }
        return out
    }
}

struct InboxScreen: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var inbox = InboxStore.shared
    @State private var loading = true
    /// The ones that were new when this screen opened keep their dot while it's open.
    @State private var newOnOpen: Set<String> = []

    var body: some View {
        MenuFrame(page: "Inbox") {
            Section {
                if loading && inbox.items.isEmpty { ProgressView() }
                if !loading && inbox.items.isEmpty { EmptyLine("Nothing in your Inbox.", icon: "tray") }
                ForEach(inbox.items) { item in
                    if item.kind == .application {
                        NavigationLink { ValidationScreen() } label: { row(item) }
                    } else if item.kind == .message, let caller = inbox.callers[item.personKey] {
                        NavigationLink { ConversationView(caller: caller, center: inbox.messages) } label: { row(item) }
                    } else if item.kind == .reply || item.kind == .joinAnswer || item.kind == .announcement {
                        NavigationLink { LetterReader(item: item) } label: { row(item, lines: 3) }
                            .accessibilityHint("Opens the whole message.")
                    } else {
                        row(item)
                    }
                }
            }
        }
        .refreshable { await load() }
        .task { await load() }
    }

    private func row(_ item: InboxItem, lines: Int? = nil) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Circle().fill(newOnOpen.contains(item.id) ? Color.accentColor : .clear).frame(width: 10, height: 10)
                .padding(.top, 8)
                .accessibilityHidden(true)
            Image(systemName: item.icon).font(AppFont.body).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(AppFont.bodyBold)
                if !item.detail.isEmpty { Text(item.detail).font(AppFont.body).lineLimit(lines) }
                if let date = item.date {
                    Text(date, style: .relative).font(AppFont.body).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityValue(newOnOpen.contains(item.id) ? "New" : "")
    }

    private func load() async {
        await inbox.refresh(session)
        newOnOpen = Set(inbox.items.filter(inbox.isNew).map(\.id))
        inbox.markAllSeen()
        loading = false
    }
}

/// One letter in full (amber 300): what it is, when it came, and every line of it.
private struct LetterReader: View {
    let item: InboxItem

    var body: some View {
        MenuFrame(page: "Message") {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Label(item.title, systemImage: item.icon).font(AppFont.bodyBold)
                        .accessibilityIdentifier("letterTitle")
                    if let date = item.date {
                        Text(date.formatted(date: .abbreviated, time: .shortened))
                            .font(AppFont.body).foregroundStyle(.secondary)
                    }
                    Text(item.detail)
                        .font(AppFont.body)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .selectableText()
                        .accessibilityIdentifier("letterText")
                }
                .padding(.vertical, 4)
            }
        }
    }
}

private extension View {
    /// Select and copy where the platform has it (Apple TV has no text selection).
    @ViewBuilder func selectableText() -> some View {
        #if os(tvOS)
        self
        #else
        textSelection(.enabled)
        #endif
    }
}
