//
//  NotificationChoices.swift
//  Legend
//
//  Settings → Notifications → Choose Notifications: one switch per challenge you're in, and general switches for replies,
//  member messages, join requests and join answers. Every switch is one iCloud subscription: on saves it, off deletes it.
//
//  REM: amber 277 (checklist #67, Rep Crew 63134f1). Settled 2026-11-08: Rep Crew's features merge into Legend ("legend bbs
//  REM: is the tie breaker"). Rep Crew's words, 2026-10-23: "the team leader toggles on and off only ones they are a member
//  REM: of, same for crew members". A challenge's switch is the same one as Notify Me on its page (one setting, two places).
//  REM: Rep Crew's "Coach only" section (who finished today on public challenges you're not in) arrived with amber 279's
//  REM: finished-today alert. Legend's Head Coach is the Sysop, so the section shows only for the Sysop. Off by default.
//  REM: Not on Apple TV: tvOS has no notification alerts.
//

import SwiftData
import SwiftUI

/// Legend's general notification switches, by subscription ID. On unless switched off.
enum LegendAlerts {
    static let replies = "legend-replies"
    static let joinRequests = "legend-join-requests"
    static let joinAnswers = "legend-join-answers"
    /// Checklist #62: a coach's announcement to all crews (AllCrewsAnnouncement.swift). On by default, as in Rep Crew.
    static let allCrews = "legend-all-crews"
    private static let offKey = "legend-alerts-off"

    static func isOn(_ id: String) -> Bool { !off.contains(id) }

    static func set(_ id: String, _ on: Bool) {
        var ids = off
        if on { ids.remove(id) } else { ids.insert(id) }
        UserDefaults.standard.set(ids.sorted().joined(separator: "\n"), forKey: offKey)
    }

    private static var off: Set<String> {
        Set((UserDefaults.standard.string(forKey: offKey) ?? "").split(separator: "\n").map(String.init))
    }
}

#if !os(tvOS)
struct NotificationChoicesScreen: View {
    @EnvironmentObject private var session: Session
    @State private var challenges: [Challenge] = []
    @State private var crewKey: String?
    /// Bumped on every switch so the bindings re-read UserDefaults.
    @State private var tick = 0
    /// Public challenges you're not in (Head Coach section).
    @State private var others: [SharedChallenge] = []

    private var leadsOne: Bool { challenges.contains { $0.leaderID == crewKey } }

    var body: some View {
        MenuFrame(page: "Notifications") {
            Section {
                if challenges.isEmpty {
                    EmptyLine("No challenges yet. Each one you start or join gets a switch here.", icon: "bell")
                }
                ForEach(challenges, id: \.crewID) { challenge in
                    Toggle(isOn: challengeBinding(challenge.crewID)) { Text(challenge.title).font(AppFont.body) }
                }
            } header: { header("Your challenges") } footer: {
                Text("Messages and announcements to everyone on the challenge.").font(AppFont.body)
            }

            Section {
                Toggle(isOn: generalBinding(LegendAlerts.replies)) { Text("Replies to you").font(AppFont.body) }
                Toggle(isOn: Binding(get: { _ = tick; return MessageCenter.alertsOn }, set: { on in
                    tick += 1
                    if let me = session.myKey { Task { await MessageCenter.setAlerts(on, myKey: me) } }
                })) { Text("Messages from members").font(AppFont.body) }
                Toggle(isOn: generalBinding(LegendAlerts.joinAnswers)) { Text("Answers to your requests").font(AppFont.body) }
                Toggle(isOn: generalBinding(LegendAlerts.allCrews)) { Text("Coach announcements").font(AppFont.body) }
                if leadsOne {
                    Toggle(isOn: generalBinding(LegendAlerts.joinRequests)) { Text("Join requests").font(AppFont.body) }
                }
            } header: { header("General") }

            if session.isSysop {
                Section {
                    if others.isEmpty {
                        EmptyLine("No other public challenges right now.", icon: "flag.checkered")
                    }
                    ForEach(others) { listing in
                        Toggle(isOn: Binding(get: { _ = tick; return SharedChallenges.coachFollows(listing.id) }, set: { on in
                            tick += 1
                            Task { await SharedChallenges.setCoachAlerts(on, crewID: listing.id) }
                        })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(listing.title).font(AppFont.body)
                                Text(listing.leaderName).font(AppFont.body).foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: { header("Head Coach") } footer: {
                    Text("Who finished today on public challenges you're not in.").font(AppFont.body)
                }
            }
        }
        .task {
            crewKey = await SharedChallenges.crewKey()
            let all = (try? ChallengeStore.container?.mainContext.fetch(FetchDescriptor<Challenge>())) ?? []
            challenges = all.filter { !$0.crewID.isEmpty && !$0.isFinished }.sorted { $0.title < $1.title }
            if session.isSysop, let crewKey {
                let mine = Set(all.map(\.crewID))
                others = await SharedChallenges.publicChallenges(crewKey: crewKey)
                    .filter { $0.isPublic && !mine.contains($0.id) }.sorted { $0.title < $1.title }
            }
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
    }

    /// The same setting as Notify Me on the challenge's page.
    private func challengeBinding(_ crewID: String) -> Binding<Bool> {
        Binding {
            _ = tick
            return SharedChallenges.notifies(crewID)
        } set: { on in
            UserDefaults.standard.set(on, forKey: SharedChallenges.notifyKey(crewID))
            tick += 1
            guard let crewKey else { return }
            Task { await SharedChallenges.subscribeToMessages(crewID: crewID, crewKey: crewKey, on: on) }
        }
    }

    private func generalBinding(_ id: String) -> Binding<Bool> {
        Binding {
            _ = tick
            return LegendAlerts.isOn(id)
        } set: { on in
            LegendAlerts.set(id, on)
            tick += 1
            guard let crewKey else { return }
            Task {
                if id == LegendAlerts.replies {
                    await SharedChallenges.setReplyAlerts(on, crewKey: crewKey)
                } else if id == LegendAlerts.allCrews {
                    await SharedChallenges.subscribeToAllCrews(officers: Array(AllCrews.officers))
                } else {
                    await SharedChallenges.subscribeToJoins(crewKey: crewKey)
                }
            }
        }
    }
}
#endif
