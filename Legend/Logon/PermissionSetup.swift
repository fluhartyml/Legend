//
//  PermissionSetup.swift
//  Legend
//
//  One screen, once, between signing on and the board: what Notifications are for, with an Allow button that brings
//  up Apple's pop-up, and a check mark once it's on. Plus the Settings row that lets you take it back.
//
//  REM: amber line 207, his word 2026-11-06: "yes build the rep crew setup screen" — brought over from Rep Crew
//  REM: (its build 221, PermissionSetup.swift). His screenshots (IMG_0775): "why Health, why Motion, why photos, each
//  REM: with a check mark once granted, before Apple's pop-up appears."
//  REM: Only Notifications here, because that is the one permission Legend asks for today. Health joins this screen
//  REM: when Rep Crew's Health features come into Legend (roadmap 225–233) — not before (no placeholders).
//  REM: iPhone and iPad only: Legend's notifications (new follower) are iOS only today.
//  REM: Line 001.2, his yes 2026-11-08: when notifications are off, show it plainly with a button that opens Legend's
//  REM: page in Settings — Apple shows its pop-up only once, so after a "no" that page is the only way back.
//  REM: Line 002.2 / feedback_settings_can_always_take_back_a_permission, his word 2026-11-06: "in settings you should
//  REM: always be able to change your mind and take back a permission."
//

#if os(iOS)
import SwiftUI
import UserNotifications

enum PermissionSetup {
    /// The setup screen was finished on this device (Continue tapped). It never shows again after that.
    static let doneKey = "permissionSetupDone"

    /// Apple's one notification question, and the push registration that goes with a yes.
    static func askNotifications() async {
        let allowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        if allowed { await MainActor.run { UIApplication.shared.registerForRemoteNotifications() } }
    }

    static func notificationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    static func isOn(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }
}

struct PermissionSetupView: View {
    @AppStorage(PermissionSetup.doneKey) private var done = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var asking = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Before you start").font(AppFont.title)
                    .accessibilityAddTraits(.isHeader)
                Text("Legend asks for one thing. Here's what it's for. You can change it later in Settings.")
                    .font(AppFont.body)

                HStack(alignment: .top, spacing: 16) {
                    Image(systemName: "bell.badge.fill").font(AppFont.heading).foregroundStyle(.tint).frame(width: 36)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Notifications").font(AppFont.heading)
                        Text("Lets Legend tell you on your lock screen when something happens for you, like a new follower.")
                            .font(AppFont.body)
                        if status == .notDetermined {
                            Button { Task { asking = true; await PermissionSetup.askNotifications(); await refresh(); asking = false } } label: {
                                Text("Allow Notifications").font(AppFont.bodyBold)
                            }
                            .buttonStyle(.bordered)
                            .tint(ButtonBlue.text)
                            .accessibilityIdentifier("allowNotifications")
                        } else if PermissionSetup.isOn(status) {
                            Label("On", systemImage: "checkmark.circle.fill")
                                .font(AppFont.bodyBold).foregroundStyle(.green)
                        } else {
                            Label("Notifications are off", systemImage: "xmark.circle.fill")
                                .font(AppFont.body).foregroundStyle(.secondary)
                            Button { open() } label: { Text("Turn On").font(AppFont.bodyBold) }
                                .buttonStyle(.bordered)
                                .tint(ButtonBlue.text)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
                .accessibilityElement(children: .contain)

                Button { done = true } label: {
                    Text("Continue").font(AppFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(ButtonBlue.filled)
                .padding(.top, 8)
                .accessibilityIdentifier("permissionSetupContinue")
            }
            .padding(24)
        }
        .disabled(asking)
        // Back from Settings: show what changed there.
        .task(id: scenePhase) { if scenePhase == .active { await refresh() } }
    }

    private func open() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
    }

    private func refresh() async { status = await PermissionSetup.notificationStatus() }
}

/// Settings → Notifications: whether notifications are on, and a button that works in every state.
/// Not asked yet → Apple's pop-up. Answered → Apple lets no app flip its own permission, so the button opens
/// Settings → Notifications → Legend, where you flip it.
struct NotificationAccessRow: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var asking = false

    private var notAsked: Bool { status == .notDetermined }
    private var on: Bool { PermissionSetup.isOn(status) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(notAsked ? "Not asked yet" : on ? "Notifications are on" : "Notifications are off",
                  systemImage: on ? "checkmark.circle.fill" : notAsked ? "questionmark.circle" : "xmark.circle.fill")
                .font(AppFont.bodyBold)
                .foregroundStyle(on ? Color.green : Color.secondary)
                .accessibilityIdentifier("notificationsStatus")
            Button { Task { await tap() } } label: {
                Text(on || notAsked ? "Access Notifications" : "Turn On").font(AppFont.bodyBold)
            }
            .buttonStyle(.bordered)
            .tint(ButtonBlue.text)
            .disabled(asking)
            .accessibilityIdentifier("accessNotifications")
            Text(notAsked ? "Apple asks whether Legend may notify you."
                          : "Opens the Settings app, under Notifications, Legend, where you can change it.")
                .font(AppFont.body).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .task(id: scenePhase) { if scenePhase == .active { status = await PermissionSetup.notificationStatus() } }
    }

    private func tap() async {
        if notAsked {
            asking = true
            await PermissionSetup.askNotifications()
            status = await PermissionSetup.notificationStatus()
            asking = false
            return
        }
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
    }
}
#endif
