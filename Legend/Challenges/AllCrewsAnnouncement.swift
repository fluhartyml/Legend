//
//  AllCrewsAnnouncement.swift
//  Legend
//
//  Coach Mode → Announce to All Crews: one announcement to everyone, shown on every challenge's Crew Messages and in the
//  Inbox, with a notification. One way, so no one can Reply All to the whole app.
//
//  REM: checklist #62 (blueprint 7.2, Rep Crew d8b4b28), his yes 2026-11-27 17:3x: "yes build all seven in legend".
//  REM: His Rep Crew words, 2026-10-23: "god mode where it goes to all crew" · "both are two separate cases of need" (a
//  REM: leader's announcement to one crew is the other case, already in CrewMessages.swift with Allow Replies, amber 272).
//  REM: Rep Crew's shape, written as a Legend-only CrewMessage (LegendTypes.crewMessage) so Smitty's phones never see it:
//    crewID "all-crews" · kind announcementOneWay · toID "all" · senderID/senderName · sentAt · title "📣 <name>"
//  REM: Counted only when CloudKit says an officer (head coach or a coach) wrote it, never the senderID field alone.
//  REM: Its row uses Coach Mode's own rule (250, coaches and the head coach), as Rep Crew put it in God Mode.
//  REM: crewID and toID are already QUERYABLE on this type (crewMessages, subscribeToMessages), so no index deploy.
//

import CloudKit
import SwiftUI

extension CrewMessage {
    static let allCrews = "all-crews"
    var isToAllCrews: Bool { crewID == Self.allCrews }
}

/// The head coach and coaches as last read from the System record (Session.refreshAccess), for lists that have no session.
enum AllCrews {
    nonisolated(unsafe) static var officers: Set<String> = []
}

extension SharedChallenges {
    /// The latest announcements to all crews, newest first, from officers only.
    static func allCrewsMessages(officers: Set<String>, crewKey: String) async -> [CrewMessage] {
        let query = CKQuery(recordType: LegendTypes.crewMessage, predicate: NSPredicate(format: "crewID == %@", CrewMessage.allCrews))
        guard let (results, _) = try? await space.records(matching: query, resultsLimit: 100) else { return [] }
        return results.compactMap { id, result -> CrewMessage? in
            guard let record = try? result.get(), let sender = record["senderID"] as? String,
                  creator(of: record, crewKey: crewKey) == sender, officers.contains(sender) else { return nil }
            return CrewMessage(id: id.recordName, crewID: CrewMessage.allCrews, text: record["text"] as? String ?? "",
                               senderID: sender, senderName: record["senderName"] as? String ?? "",
                               kind: .announcementOneWay, toID: CrewMessage.everyone,
                               sentAt: record["sentAt"] as? Date ?? record.creationDate ?? .distantPast)
        }
        .sorted { $0.sentAt > $1.sentAt }
        .prefix(10).map { $0 }
    }

    /// Every device: a notification for each announcement to all crews from an officer (Settings → Notifications).
    static func subscribeToAllCrews(officers: [String]) async {
        #if !os(tvOS)
        let id = LegendAlerts.allCrews
        guard LegendAlerts.isOn(id), !officers.isEmpty else {
            _ = try? await space.modifySubscriptions(saving: [], deleting: [id])
            return
        }
        let sub = CKQuerySubscription(recordType: LegendTypes.crewMessage,
                                      predicate: NSPredicate(format: "crewID == %@ AND senderID IN %@", CrewMessage.allCrews, officers),
                                      subscriptionID: id, options: [.firesOnRecordCreation])
        let info = CKSubscription.NotificationInfo()
        info.titleLocalizationKey = "%1$@"
        info.titleLocalizationArgs = ["title"]
        info.alertLocalizationKey = "%1$@"
        info.alertLocalizationArgs = ["text"]
        info.soundName = "default"
        // No Reply actions: one way (CrewReplies.oneWayCategory has none).
        info.category = CrewReplies.oneWayCategory
        _ = try? await space.modifySubscriptions(saving: [sub], deleting: [])
        #endif
    }
}

/// Coach Mode → Announce to All Crews.
struct AllCrewsAnnouncementScreen: View {
    @EnvironmentObject private var session: Session
    @State private var draft = ""
    @State private var sent: [CrewMessage] = []
    @State private var sending = false
    @State private var note: String?

    private var officers: Set<String> {
        guard let system = session.system else { return [] }
        return Set([system.sysop] + system.coSysops)
    }

    var body: some View {
        MenuFrame(page: "Announce to All Crews") {
            Section {
                TextField("Your announcement", text: $draft, axis: .vertical)
                    .font(AppFont.body)
                    .accessibilityIdentifier("allCrewsDraft")
                Button { Task { await send() } } label: {
                    Label(sending ? "Sending…" : "Send to All Crews", systemImage: "megaphone.fill").font(AppFont.bodyBold)
                }
                .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("allCrewsSend")
                if let note { Text(note).font(AppFont.body) }
            } footer: {
                Text("It shows on every challenge and in everyone's Inbox, with a notification. One way: no replies.").font(AppFont.body)
            }
            Section {
                if sent.isEmpty { EmptyLine("No announcements to all crews yet.", icon: "megaphone") }
                ForEach(sent) { message in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(message.senderID == session.myKey ? "You" : message.senderName).font(AppFont.bodyBold)
                            Spacer()
                            Text(message.sentAt, style: .relative).font(AppFont.body).foregroundStyle(.secondary)
                        }
                        Text(message.text).font(AppFont.body)
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("Sent").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard let key = session.myKey else { return }
        sent = await SharedChallenges.allCrewsMessages(officers: officers, crewKey: key)
    }

    private func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let key = session.myKey else { return }
        sending = true
        note = nil
        let name = session.me?.handle ?? "Coach"
        if await SharedChallenges.sendMessage(text, crewID: CrewMessage.allCrews, kind: .announcementOneWay,
                                              senderName: name.isEmpty ? "Coach" : name, crewKey: key) {
            draft = ""
            note = "Sent to all crews."
            await load()
        } else {
            note = "That didn't send. Check iCloud in Settings and try again."
        }
        sending = false
    }
}
