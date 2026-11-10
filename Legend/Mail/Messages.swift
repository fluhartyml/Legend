//
//  Messages.swift
//  Legend
//
//  Comms → Messages: quick messages between members, one conversation per person, any length. Each one is sealed so
//  only the two of you can read it (MessageLock.swift). Real email stays in Apple Mail.
//
//  REM: amber 100, his word 2026-11-08: "these arnt supposed to be real emails, real emails are done via apple mail these
//  REM: are quick one or two line messages probably less than 255 characters but i dont want to limit them".
//  REM: Renegade's MM (read) and ME (enter) — the two planned rows on Comms become this one screen.
//  REM: Blocked both ways stays hidden here too (his word 2026-11-02: "dead to me").
//  REM: amber 275 (Rep Crew 130d486, "direct messages to a member's Inbox"): settled 2026-11-08, Rep Crew's features merge
//  REM: into Legend, "legend bbs is the tie breaker". Legend's sealed Messages ARE the direct messages, open to any member
//  REM: (not only coaches, as in Rep Crew). What 275 adds: each one also lands in the Inbox (Inbox.swift), and a
//  REM: notification with Reply. No schema change: same MemberNote records.
//

import SwiftUI

@MainActor
final class MessageCenter: ObservableObject {
    struct Line: Identifiable, Equatable {
        let id: String
        let fromMe: Bool
        let text: String
        let sent: Date?
    }

    @Published var byPerson: [String: [Line]] = [:]
    @Published var problem: String?
    private var keys: [String: Data] = [:]

    // MARK: Alerts (amber 275)

    static let category = "LEGEND_MEMBER_NOTE"
    /// Who I am, for a Reply typed on a notification (the app may not be logged on then).
    static let myKeyKey = "legend-message-my-key"
    private static let alertsKey = "legend-message-alerts"
    private static var subscribedThisLaunch = false
    /// On unless turned off on the Messages screen (the same default as crew messages, amber 271).
    static var alertsOn: Bool { UserDefaults.standard.object(forKey: alertsKey) as? Bool ?? true }

    static func setAlerts(_ on: Bool, myKey: String) async {
        UserDefaults.standard.set(on, forKey: alertsKey)
        await Board.setMessageAlerts(on, myKey: myKey)
    }

    /// Reply from the notification: sealed here, sent like any other message.
    static func replyFromAlert(_ text: String, to other: String, myKey: String) async {
        _ = await MessageCenter().send(text, to: other, myKey: myKey)
    }

    /// Publish my key (first time) and read every message to or from me.
    func load(myKey: String) async {
        UserDefaults.standard.set(myKey, forKey: Self.myKeyKey)
        if !Self.subscribedThisLaunch {
            Self.subscribedThisLaunch = true
            await Board.setMessageAlerts(Self.alertsOn, myKey: myKey)
        }
        do {
            let mine = try MessageLock.myKey().publicKey.rawRepresentation
            if try await Board.messageKey(of: myKey) != mine { try await Board.saveMessageKey(mine, myKey: myKey) }
            var next: [String: [Line]] = [:]
            for note in try await Board.notes(myKey: myKey) {
                let other = note.fromKey == myKey ? note.toKey : note.fromKey
                guard let theirs = try await key(of: other) else { continue }
                let text = (try? MessageLock.open(note.sealed, theirPublic: theirs, keys: [note.fromKey, note.toKey]))
                    ?? "This message can't be opened on this device."
                next[other, default: []].append(Line(id: note.id, fromMe: note.fromKey == myKey, text: text, sent: note.sent))
            }
            byPerson = next.mapValues { $0.sorted { ($0.sent ?? .distantPast) < ($1.sent ?? .distantPast) } }
            problem = nil
        } catch {
            problem = Board.explain(error)
        }
    }

    func send(_ text: String, to other: String, myKey: String) async -> Bool {
        do {
            guard let theirs = try await key(of: other) else {
                problem = "They haven't opened Messages yet, so there's no way to lock a message for them. Try again after they do."
                return false
            }
            let sealed = try MessageLock.seal(text, theirPublic: theirs, keys: [myKey, other])
            try await Board.sendNote(sealed, to: other, myKey: myKey)
            byPerson[other, default: []].append(Line(id: UUID().uuidString, fromMe: true, text: text, sent: .now))
            problem = nil
            return true
        } catch {
            problem = Board.explain(error)
            return false
        }
    }

    private func key(of person: String) async throws -> Data? {
        if let known = keys[person] { return known }
        let found = try await Board.messageKey(of: person)
        keys[person] = found
        return found
    }
}

struct MessagesScreen: View {
    @EnvironmentObject private var session: Session
    @StateObject private var center = MessageCenter()
    @State private var handles: [String: Caller] = [:]
    @State private var loaded = false
    @State private var alerts = MessageCenter.alertsOn

    private var people: [String] {
        center.byPerson.keys.filter { !session.hidden.contains($0) }
            .sorted { (center.byPerson[$0]?.last?.sent ?? .distantPast) > (center.byPerson[$1]?.last?.sent ?? .distantPast) }
    }

    var body: some View {
        MenuFrame(page: "Messages") {
            Section {
                if loaded && people.isEmpty {
                    EmptyLine("Messages with other members show up here. Open someone's page and tap Send a Message.", icon: "bubble.left.and.text.bubble.right")
                }
                ForEach(people, id: \.self) { person in
                    NavigationLink {
                        if let caller = handles[person] { ConversationView(caller: caller, center: center) }
                    } label: {
                        HStack(spacing: 12) {
                            CallerAvatar(key: person)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(handles[person]?.handle ?? "Someone").font(AppFont.bodyBold)
                                Text(center.byPerson[person]?.last?.text ?? "").font(AppFont.body).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                }
            } footer: {
                Text("Only you and the other person can read these. Real email goes through Apple Mail.").font(AppFont.body)
            }
            #if !os(tvOS)
            // REM: amber 275: a notification when someone messages you, with Reply on it.
            Section {
                Toggle(isOn: Binding(get: { alerts }, set: { on in
                    alerts = on
                    if let me = session.myKey { Task { await MessageCenter.setAlerts(on, myKey: me) } }
                })) {
                    Text("Notify me of new messages").font(AppFont.body)
                }
            }
            #endif
            if let problem = center.problem {
                Section { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            }
        }
        .task { if !loaded { await refresh() } }
        .refreshable { await refresh() }
    }

    private func refresh() async {
        guard let me = session.myKey else { return }
        await center.load(myKey: me)
        if let all = try? await Board.allCallers() { handles = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }) }
        loaded = true
    }
}

/// One conversation: the messages, oldest first, and a box to write the next one. No length limit.
struct ConversationView: View {
    @EnvironmentObject private var session: Session
    let caller: Caller
    @ObservedObject var center: MessageCenter
    @State private var draft = ""
    @State private var sending = false

    var body: some View {
        MenuFrame(page: caller.handle) {
            Section {
                ForEach(center.byPerson[caller.id] ?? []) { line in
                    VStack(alignment: line.fromMe ? .trailing : .leading, spacing: 2) {
                        Text(line.text).font(AppFont.body).fixedSize(horizontal: false, vertical: true)
                            .padding(10)
                            .background(line.fromMe ? ButtonBlue.filled.opacity(0.25) : Color.secondary.opacity(0.15),
                                        in: RoundedRectangle(cornerRadius: 12))
                        Text(line.sent?.formatted(date: .abbreviated, time: .shortened) ?? "").font(AppFont.body).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: line.fromMe ? .trailing : .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(line.fromMe ? "You" : caller.handle): \(line.text)")
                }
                if (center.byPerson[caller.id] ?? []).isEmpty {
                    EmptyLine("No messages with \(caller.handle) yet.", icon: "bubble.left")
                }
            }
            Section {
                TextField("Message \(caller.handle)", text: $draft, axis: .vertical).font(AppFont.body).lineLimit(1...8)
                    .accessibilityIdentifier("messageDraft")
                Button { Task { await send() } } label: {
                    Label("Send", systemImage: "paperplane.fill").font(AppFont.bodyBold)
                }
                .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                // REM: LF-010, his words: "'@user' should be inter app communications and user@emailadd.com should be
                // REM: directed to the apple mail client ... if it was toggled public". Send above is the in-app reply;
                // REM: Email shows only when they turned on Show my email.
                #if !os(tvOS)
                if let email = caller.publicEmail?.trimmingCharacters(in: .whitespaces), !email.isEmpty,
                   let url = URL(string: "mailto:\(email)") {
                    Link(destination: url) {
                        Label("Email", systemImage: "envelope.fill").font(AppFont.bodyBold)
                    }
                    .accessibilityLabel("Email \(caller.handle)")
                    .accessibilityIdentifier("conversationEmail")
                }
                #endif
            }
            if let problem = center.problem {
                Section { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            }
        }
    }

    private func send() async {
        guard let me = session.myKey else { return }
        sending = true
        if await center.send(draft.trimmingCharacters(in: .whitespacesAndNewlines), to: caller.id, myKey: me) { draft = "" }
        sending = false
    }
}

/// "Send a Message" on someone's page: opens your conversation with them.
struct SendMessageLink: View {
    @EnvironmentObject private var session: Session
    let caller: Caller
    @StateObject private var center = MessageCenter()

    var body: some View {
        Section {
            NavigationLink {
                ConversationView(caller: caller, center: center)
                    .task { if let me = session.myKey { await center.load(myKey: me) } }
            } label: {
                Label("Send a Message", systemImage: "bubble.left.fill").font(AppFont.bodyBold)
            }
        }
    }
}
