//
//  CrewMessages.swift
//  Legend
//
//  Short messages on a shared challenge: the leader's announcements, anyone's message to the crew, and Reply (the
//  sender only) or Reply All (the whole crew) — in the app, or typed right into the notification on iPhone and iPad.
//
//  REM: amber 271 (checklist #61, Rep Crew 88e220b, 63134f1). Settled 2026-11-08: Rep Crew's features merge into Legend.
//  REM: His Rep Crew design, 2026-10-22: short motivational messages, not a chat; the leader sends announcements, anyone
//  REM: can message the whole crew, and a notification can be answered from the lock screen with Reply or Reply All.
//  REM: Rep Crew's own record type in its container (his 21:1x "keep using the rep crew icloud container"), so a crew
//  REM: talks across both apps and nothing new goes into iCloud's schema:
//    CrewMessage  crewID, text, senderID, senderName, kind, toID ("all" or one person), sentAt, title
//  REM: Legend's own subscription IDs ("legend-crew-<id>", "legend-replies"), so Rep Crew's in the same container are
//  REM: left alone. Notify Me is a switch per challenge, right here (on by default, like Rep Crew's).
//  REM: Apple TV has no typed notification replies, and Legend on the Mac has no push yet: both answer in the app.
//  REM: Someone the leader banned (amber 267) is hidden. Removing messages and must-read come with lines 272–273.

import CloudKit
import SwiftData
import SwiftUI
import UserNotifications

struct CrewMessage: Identifiable, Equatable {
    /// REM: amber 279 (Rep Crew 2a27eb1): "finished" is the same kind Rep Crew writes, so both apps see each other's 🏁.
    enum Kind: String { case announcement, announcementOneWay, message, reply, finished }

    let id: String
    let crewID: String
    let text: String
    let senderID: String
    let senderName: String
    let kind: Kind
    let toID: String
    let sentAt: Date
    /// Blueprint 3.3 (Question 8, his "Add it please yes" 2026-11-27 13:59): the comment this one answers, so a reply
    /// shows under it. Nil on everything else and on messages sent before.
    var replyTo: String? = nil

    static let everyone = "all"
    var canReply: Bool { kind != .announcementOneWay }
}

extension SharedChallenges {
    static func sendMessage(_ text: String, crewID: String, kind: CrewMessage.Kind, to toID: String = CrewMessage.everyone,
                            senderName: String, crewKey: String, replyTo: String? = nil) async -> Bool {
        let record = CKRecord(recordType: LegendTypes.crewMessage)
        if let replyTo { record["replyTo"] = replyTo }   // Blueprint 3.3
        record["crewID"] = crewID
        record["text"] = text
        record["senderID"] = crewKey
        record["senderName"] = senderName
        record["kind"] = kind.rawValue
        record["toID"] = toID
        record["sentAt"] = Date.now
        switch kind {
        case .announcement, .announcementOneWay: record["title"] = "📣 \(senderName)"
        case .message: record["title"] = senderName
        case .reply: record["title"] = "\(senderName) replied"
        case .finished: record["title"] = "🏁 \(senderName)"
        }
        return (try? await space.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)) != nil
    }

    /// The crew's last ten messages that are yours to see: everything to all, plus replies to or from you.
    /// A message counts only when its sender made it.
    static func crewMessages(crewID: String, leaderID: String, crewKey: String) async -> [CrewMessage] {
        let query = CKQuery(recordType: LegendTypes.crewMessage, predicate: NSPredicate(format: "crewID == %@", crewID))
        guard let (results, _) = try? await space.records(matching: query, resultsLimit: 100) else { return [] }
        let banned = await banned(crewID: crewID, leaderID: leaderID, crewKey: crewKey)
        return results.compactMap { id, result -> CrewMessage? in
            guard let record = try? result.get(), let kind = (record["kind"] as? String).flatMap(CrewMessage.Kind.init),
                  let sender = record["senderID"] as? String, creator(of: record, crewKey: crewKey) == sender,
                  !banned.contains(sender) else { return nil }
            return CrewMessage(id: id.recordName, crewID: crewID, text: record["text"] as? String ?? "",
                               senderID: sender, senderName: record["senderName"] as? String ?? "",
                               kind: kind, toID: record["toID"] as? String ?? CrewMessage.everyone,
                               sentAt: record["sentAt"] as? Date ?? record.creationDate ?? .distantPast,
                               replyTo: record["replyTo"] as? String)
        }
        .filter { $0.toID == CrewMessage.everyone || $0.toID == crewKey || $0.senderID == crewKey }
        .sorted { $0.sentAt > $1.sentAt }
        .prefix(10).map { $0 }
    }

    // MARK: Notifications

    static func notifyKey(_ crewID: String) -> String { "legend-crew-notify-\(crewID)" }
    static func notifies(_ crewID: String) -> Bool { UserDefaults.standard.object(forKey: notifyKey(crewID)) as? Bool ?? true }

    /// This challenge's messages to everyone, and replies to you, as notifications (or not). Safe to run every time.
    static func subscribeToMessages(crewID: String, crewKey: String, on: Bool) async {
        #if !os(tvOS)
        let crewSub = "legend-crew-\(crewID)"
        guard on else {
            _ = try? await space.modifySubscriptions(saving: [], deleting: [crewSub])
            return
        }
        let toAll = CKQuerySubscription(recordType: LegendTypes.crewMessage,
                                        predicate: NSPredicate(format: "crewID == %@ AND toID == %@", crewID, CrewMessage.everyone),
                                        subscriptionID: crewSub, options: [.firesOnRecordCreation])
        toAll.notificationInfo = messageInfo()
        let replies = CKQuerySubscription(recordType: LegendTypes.crewMessage,
                                          predicate: NSPredicate(format: "toID == %@ AND kind == %@", crewKey, CrewMessage.Kind.reply.rawValue),
                                          subscriptionID: "legend-replies", options: [.firesOnRecordCreation])
        replies.notificationInfo = messageInfo()
        // REM: amber 277: "Replies to you" is its own switch in Settings → Notifications (NotificationChoices.swift).
        if LegendAlerts.isOn(LegendAlerts.replies) {
            _ = try? await space.modifySubscriptions(saving: [toAll, replies], deleting: [])
        } else {
            _ = try? await space.modifySubscriptions(saving: [toAll], deleting: [])
        }
        #endif
    }

    /// REM: amber 278 (checklist #68, Rep Crew a5537a2): every challenge you're in subscribes when Legend opens, not only
    /// REM: when its page is shown, and once per crew: in Rep Crew, two copies of one challenge listed its crewID twice and
    /// REM: CloudKit refused the whole save ("You can't save the same subscription twice", 2026-10-24). Once per launch.
    @MainActor private static var subscribedAll = false

    @MainActor static func subscribeAllCrews() async {
        guard !subscribedAll, let crewKey = await crewKey() else { return }
        subscribedAll = true
        let all = (try? ChallengeStore.container?.mainContext.fetch(FetchDescriptor<Challenge>())) ?? []
        for crewID in Set(all.filter { !$0.crewID.isEmpty && !$0.isFinished }.map(\.crewID)) {
            await subscribeToMessages(crewID: crewID, crewKey: crewKey, on: notifies(crewID))
        }
        await subscribeToJoins(crewKey: crewKey)
        await GroupThreads.subscribe(crewKey: crewKey)   // Blueprint 4.1: invites and answers to a leader
    }

    /// REM: amber 279 + 277's Coach-only switch: the Head Coach (Legend's Sysop) can hear who finished today on a public
    /// REM: challenge they're not in. Off by default, one subscription per challenge.
    static func coachKey(_ crewID: String) -> String { "legend-coach-\(crewID)" }
    static func coachFollows(_ crewID: String) -> Bool { UserDefaults.standard.bool(forKey: coachKey(crewID)) }

    static func setCoachAlerts(_ on: Bool, crewID: String) async {
        UserDefaults.standard.set(on, forKey: coachKey(crewID))
        #if !os(tvOS)
        let id = coachKey(crewID)
        guard on else {
            _ = try? await space.modifySubscriptions(saving: [], deleting: [id])
            return
        }
        let finished = CKQuerySubscription(recordType: LegendTypes.crewMessage,
                                           predicate: NSPredicate(format: "crewID == %@ AND kind == %@", crewID, CrewMessage.Kind.finished.rawValue),
                                           subscriptionID: id, options: [.firesOnRecordCreation])
        finished.notificationInfo = messageInfo()
        _ = try? await space.modifySubscriptions(saving: [finished], deleting: [])
        #endif
    }

    /// Settings → Notifications → Replies to you (amber 277).
    static func setReplyAlerts(_ on: Bool, crewKey: String) async {
        #if !os(tvOS)
        guard on else {
            _ = try? await space.modifySubscriptions(saving: [], deleting: ["legend-replies"])
            return
        }
        let replies = CKQuerySubscription(recordType: LegendTypes.crewMessage,
                                          predicate: NSPredicate(format: "toID == %@ AND kind == %@", crewKey, CrewMessage.Kind.reply.rawValue),
                                          subscriptionID: "legend-replies", options: [.firesOnRecordCreation])
        replies.notificationInfo = messageInfo()
        _ = try? await space.modifySubscriptions(saving: [replies], deleting: [])
        #endif
    }

    #if !os(tvOS)
    private static func messageInfo() -> CKSubscription.NotificationInfo {
        let info = CKSubscription.NotificationInfo()
        info.titleLocalizationKey = "%1$@"
        info.titleLocalizationArgs = ["title"]
        info.alertLocalizationKey = "%1$@"
        info.alertLocalizationArgs = ["text"]
        info.soundName = "default"
        info.category = CrewReplies.category
        // What a Reply / Reply All from the notification needs to know.
        info.desiredKeys = ["crewID", "senderID", "senderName", "kind"]
        return info
    }
    #endif
}

// MARK: - Reply / Reply All from the notification

/// REM: a delegate also lets notifications show while Legend is open (without one, iOS keeps them quiet in front).
final class CrewReplies: NSObject, UNUserNotificationCenterDelegate {
    static let shared = CrewReplies()
    static let category = "LEGEND_CREW_MESSAGE"
    /// Checklist #62: announcements to all crews take no replies, so their category has no actions.
    static let oneWayCategory = "LEGEND_ALL_CREWS"
    static let senderNameKey = "legend-crew-sender-name"

    /// Called once at launch (LegendApp).
    func install() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        #if !os(tvOS)
        let reply = UNTextInputNotificationAction(identifier: "reply", title: "Reply", options: [],
                                                  textInputButtonTitle: "Send", textInputPlaceholder: "Reply to the sender")
        let replyAll = UNTextInputNotificationAction(identifier: "replyAll", title: "Reply All", options: [],
                                                     textInputButtonTitle: "Send", textInputPlaceholder: "Reply to the crew")
        // REM: amber 275: a member's direct message (Messages) gets Reply too; the answer is sealed on this device.
        let replyToNote = UNTextInputNotificationAction(identifier: "reply", title: "Reply", options: [],
                                                        textInputButtonTitle: "Send", textInputPlaceholder: "Reply")
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.category, actions: [reply, replyAll], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: MessageCenter.category, actions: [replyToNote], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: Self.oneWayCategory, actions: [], intentIdentifiers: [], options: []),
        ])
        #endif
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    #if !os(tvOS)
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let typed = response as? UNTextInputNotificationResponse,
              let note = CKNotification(fromRemoteNotificationDictionary: response.notification.request.content.userInfo)
                as? CKQueryNotification,
              let fields = note.recordFields else { return }
        let text = typed.userText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if response.notification.request.content.categoryIdentifier == MessageCenter.category {
            guard let from = fields["fromKey"] as? String,
                  let me = UserDefaults.standard.string(forKey: MessageCenter.myKeyKey) else { return }
            await MessageCenter.replyFromAlert(text, to: from, myKey: me)
            return
        }
        guard let crewID = fields["crewID"] as? String, let senderID = fields["senderID"] as? String,
              let me = await SharedChallenges.crewKey() else { return }
        let name = UserDefaults.standard.string(forKey: Self.senderNameKey) ?? "A member"
        let toAll = response.actionIdentifier == "replyAll"
        _ = await SharedChallenges.sendMessage(text, crewID: crewID, kind: toAll ? .message : .reply,
                                               to: toAll ? CrewMessage.everyone : senderID, senderName: name, crewKey: me)
    }
    #endif
}

// MARK: - On a challenge's page

struct CrewMessagesSection: View {
    /// The thread: a challenge's ID, or a group-to-group thread's ID (blueprint 4.2).
    let crewID: String
    let leaderID: String
    let crewKey: String
    /// Blueprint 4.2: a group-to-group thread has no announcements; everyone just talks.
    var announces = true
    var header = "Crew Messages"

    init(challenge: SharedChallenge, crewKey: String) {
        crewID = challenge.id
        leaderID = challenge.leaderID
        self.crewKey = crewKey
    }

    /// Blueprint 4.2 (C-008): the shared thread between two groups, with the same list and reply code.
    init(threadID: String, leaderID: String, crewKey: String, header: String) {
        crewID = threadID
        self.leaderID = leaderID
        self.crewKey = crewKey
        announces = false
        self.header = header
    }
    @EnvironmentObject private var session: Session
    @State private var messages: [CrewMessage] = []
    @State private var draft = ""
    /// Who the draft goes to: nil = everyone; a message = Reply to its sender only.
    @State private var replyingTo: CrewMessage?
    /// Reply All: a message to everyone, never an announcement, even from the leader.
    @State private var replyAll = false
    /// Blueprint 3.3: the message a Reply All answers, so it shows under it too.
    @State private var replyAllTo: CrewMessage?
    /// REM: amber 272 (Rep Crew 452ed90): the leader's Allow Replies switch; off sends a one-way announcement.
    @State private var allowReplies = true
    @State private var sending = false
    @State private var problem: String?
    @State private var notify = true

    private var isLeader: Bool { announces && leaderID == crewKey }
    private var handle: String { session.me?.handle ?? "A member" }

    var body: some View {
        Section {
            if messages.isEmpty {
                EmptyLine("No messages yet.", icon: "bubble.left")
            }
            // REM: blueprint 3.3 (C-007): replies sit under the comment they answer (replyTo), indented; the rest by time.
            ForEach(threaded, id: \.message.id) { item in
                let message = item.message
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        if message.kind == .announcement || message.kind == .announcementOneWay {
                            Image(systemName: "megaphone.fill").accessibilityLabel("Announcement")
                        }
                        Text(message.senderID == crewKey ? "You" : message.senderName).font(AppFont.bodyBold)
                        if message.isToAllCrews { Text("· to all crews").font(AppFont.body).foregroundStyle(.secondary) }
                        if message.kind == .reply { Text("· reply").font(AppFont.body).foregroundStyle(.secondary) }
                        if message.kind == .finished { Text("🏁").accessibilityLabel("Finished today") }
                        Spacer()
                        Text(message.sentAt, style: .relative).font(AppFont.body).foregroundStyle(.secondary)
                    }
                    Text(message.text).font(AppFont.body)
                    if message.canReply && message.senderID != crewKey {
                        HStack(spacing: 20) {
                            Button("Reply") { replyingTo = message; replyAll = false }.font(AppFont.bodyBold)
                            Button("Reply All") { replyingTo = nil; replyAll = true; replyAllTo = message }.font(AppFont.bodyBold)
                        }
                        .buttonStyle(.borderless)
                    }
                }
                .padding(.vertical, 4)
                .padding(.leading, item.isReply ? 24 : 0)
            }
            VStack(alignment: .leading, spacing: 8) {
                if replyingTo != nil || replyAll {
                    HStack {
                        Text(replyingTo.map { "Reply to \($0.senderName)" } ?? "Reply All").font(AppFont.body).foregroundStyle(.secondary)
                        Spacer()
                        Button("Cancel Reply") { replyingTo = nil; replyAll = false; replyAllTo = nil }.font(AppFont.body).buttonStyle(.borderless)
                    }
                }
                TextField(replyingTo != nil || replyAll ? "Your reply" : isLeader ? "Your announcement" : announces ? "Your message to the crew" : "Your message to both groups",
                          text: $draft, axis: .vertical)
                    .font(AppFont.body)
                    .accessibilityIdentifier("crewMessageDraft")
                if isLeader && replyingTo == nil && !replyAll {
                    Toggle(isOn: $allowReplies) { Text("Allow Replies").font(AppFont.bodyBold) }
                        .accessibilityIdentifier("allowReplies")
                }
                Button { Task { await send() } } label: {
                    Label(replyingTo != nil || replyAll ? "Send Reply" : isLeader ? "Send an Announcement" : announces ? "Message the Crew" : "Message Both Groups",
                          systemImage: isLeader && replyingTo == nil && !replyAll ? "megaphone.fill" : "paperplane.fill")
                        .font(AppFont.bodyBold)
                }
                .buttonStyle(.borderless)
                .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("crewMessageSend")
            }
            #if !os(tvOS)
            Toggle(isOn: $notify) { Text("Notify Me").font(AppFont.bodyBold) }
                .onChange(of: notify) { _, on in
                    UserDefaults.standard.set(on, forKey: SharedChallenges.notifyKey(crewID))
                    Task { await SharedChallenges.subscribeToMessages(crewID: crewID, crewKey: crewKey, on: on) }
                }
            #endif
            if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
        } header: {
            Text(header).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
        .task(id: crewID) {
            UserDefaults.standard.set(handle, forKey: CrewReplies.senderNameKey)
            notify = SharedChallenges.notifies(crewID)
            await SharedChallenges.subscribeToMessages(crewID: crewID, crewKey: crewKey, on: notify)
            await load()
        }
    }

    /// Newest first, each followed by its replies (oldest reply first). A reply whose comment isn't shown stands alone.
    private var threaded: [(message: CrewMessage, isReply: Bool)] {
        let ids = Set(messages.map(\.id))
        let tops = messages.filter { $0.replyTo == nil || !ids.contains($0.replyTo!) }
        return tops.flatMap { top in
            [(top, false)] + messages.filter { $0.replyTo == top.id }.sorted { $0.sentAt < $1.sentAt }.map { ($0, true) }
        }
    }

    private func load() async {
        let crew = await SharedChallenges.crewMessages(crewID: crewID, leaderID: leaderID, crewKey: crewKey)
        // REM: checklist #62: a coach's announcement to all crews shows on every challenge (not on group-to-group threads).
        guard announces, let system = session.system else { messages = crew; return }
        let all = await SharedChallenges.allCrewsMessages(officers: Set([system.sysop] + system.coSysops), crewKey: crewKey)
        messages = (crew + all).sorted { $0.sentAt > $1.sentAt }
    }

    private func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        sending = true
        problem = nil
        let kind: CrewMessage.Kind = replyingTo != nil ? .reply
            : isLeader && !replyAll ? (allowReplies ? .announcement : .announcementOneWay) : .message
        if await SharedChallenges.sendMessage(text, crewID: crewID, kind: kind,
                                              to: replyingTo?.senderID ?? CrewMessage.everyone, senderName: handle, crewKey: crewKey,
                                              replyTo: (replyingTo ?? replyAllTo)?.id) {
            draft = ""
            replyingTo = nil
            replyAll = false
            replyAllTo = nil
            await load()
        } else {
            problem = "That didn't send. Check iCloud in Settings and try again."
        }
        sending = false
    }
}
