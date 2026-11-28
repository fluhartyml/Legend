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
//  REM: Amber line 001 (2026-11-08): the Health row joined with Legend's first Health feature — Start Routine saves
//  REM: each set to Health (HealthSets.swift). It shows only where Health exists (iPhone; iPad with Health).
//  REM: iPhone and iPad only: Legend's notifications (new follower) are iOS only today.
//  REM: Line 001.2, his yes 2026-11-08: when notifications are off, show it plainly with a button that opens Legend's
//  REM: page in Settings — Apple shows its pop-up only once, so after a "no" that page is the only way back.
//  REM: Line 002.2 / feedback_settings_can_always_take_back_a_permission, his word 2026-11-06: "in settings you should
//  REM: always be able to change your mind and take back a permission."
//
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

// REM: amber 298 (2026-11-09), all clients equal (his word 11-08): the Mac schedules reminders and challenge alerts
// REM: too, so it gets the same Access Notifications row. The enum and the row build for iOS and macOS; the setup
// REM: screen and Health stay iPhone/iPad (no Health on the Mac). tvOS shows no alerts, so it has no row.
#if os(iOS) || os(macOS)
import SwiftUI
import UserNotifications
#if os(iOS)
import HealthKit
#endif

enum PermissionSetup {
    /// The setup screen was finished on this device (Continue tapped). It never shows again after that.
    static let doneKey = "permissionSetupDone"

    /// Apple's one notification question, and the push registration that goes with a yes.
    static func askNotifications() async {
        let allowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        #if os(iOS)
        // REM: the Mac has no push entitlement yet (line 278, asked in OVERNIGHT-QUESTIONS), so only iOS registers.
        if allowed { await MainActor.run { UIApplication.shared.registerForRemoteNotifications() } }
        #else
        _ = allowed
        #endif
    }

    static func notificationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    static func isOn(_ status: UNAuthorizationStatus) -> Bool {
        #if os(iOS)
        status == .authorized || status == .provisional || status == .ephemeral
        #else
        status == .authorized || status == .provisional
        #endif
    }
}
#endif

#if os(iOS)

struct PermissionSetupView: View {
    @AppStorage(PermissionSetup.doneKey) private var done = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var health: HKAuthorizationStatus = .notDetermined
    @State private var asking = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Before you start").font(AppFont.title)
                    .accessibilityAddTraits(.isHeader)
                Text(HealthSets.available
                     ? "Rep Crew Accountability asks for two things. Here's what each one is for. You can change either one later in Settings."
                     : "Rep Crew Accountability asks for one thing. Here's what it's for. You can change it later in Settings.")
                    .font(AppFont.body)

                HStack(alignment: .top, spacing: 16) {
                    Image(systemName: "bell.badge.fill").font(AppFont.heading).foregroundStyle(.tint).frame(width: 36)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Notifications").font(AppFont.heading)
                        Text("Lets Rep Crew Accountability tell you on your lock screen when something happens for you, like a new follower.")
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

                if HealthSets.available {
                    healthRow
                }

                // REM: amber 003: pick what you do. Changeable in Settings → Exercises.
                // REM: LF-003, his words: "What do you do? It's not a job application. What are your interests or what can
                // REM: rep crew accountability do to assist your health journey" · "a grandma mall walker would be scared
                // REM: away from the app". Asked as interests, warmly, every pace welcome; the questions open under each pick.
                VStack(alignment: .leading, spacing: 12) {
                    Text("What do you enjoy?").font(AppFont.heading)
                        .accessibilityAddTraits(.isHeader)
                    Text("Every pace counts here, from a stroll around the mall to training for a race. Turn on anything you like doing, or would like to try, and answer a quick question or two so your challenges fit you.")
                        .font(AppFont.body)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("New Challenge offers one-tap exercises from what you pick. You can skip this, change it any time in Settings, and still type any exercise.")
                        .font(AppFont.body).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ExerciseKindsChecklist()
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

    /// Amber line 001: the Health row. Apple tells an app only whether it may SAVE to Health, so the check mark
    /// is for saving, and the note says so plainly about reading rather than show a check mark that might be false.
    private var healthRow: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: "heart.fill").font(AppFont.heading).foregroundStyle(.tint).frame(width: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text("Apple Health").font(AppFont.heading)
                Text("Saves each set you time in a challenge as a workout, checks your workouts so one done with another app isn't saved twice, and shows your exercise minutes, flights climbed and VO₂ max on Challenges. It stays on this \(device).")
                    .font(AppFont.body)
                switch health {
                case .notDetermined:
                    Button { Task { asking = true; await HealthSets.ask(); await refresh(); asking = false } } label: {
                        Text("Allow Health").font(AppFont.bodyBold)
                    }
                    .buttonStyle(.bordered)
                    .tint(ButtonBlue.text)
                    .accessibilityIdentifier("allowHealth")
                case .sharingAuthorized:
                    Label("Saving your sets is on", systemImage: "checkmark.circle.fill")
                        .font(AppFont.bodyBold).foregroundStyle(.green)
                default:
                    Label("Saving your sets is off. Turn it on in the Health app, your picture, Apps, \(Client.appName).", systemImage: "xmark.circle.fill")
                        .font(AppFont.body).foregroundStyle(.secondary)
                }
                if health != .notDetermined {
                    Text("Apple doesn't tell any app whether it may read your Health data, to protect your privacy.")
                        .font(AppFont.body).foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
    }

    /// "iPad" on an iPad (the Mediaworks iPad catch, build 243: "It says 'on this iPhone' i am on an ipad").
    private var device: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }

    private func open() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
    }

    private func refresh() async {
        status = await PermissionSetup.notificationStatus()
        health = HealthSets.savingStatus
    }
}

/// Settings → Health: whether saving sets to Health is on, and a button that works in every state.
/// Not asked yet → Apple's pop-up. Answered → no app can flip its own Health access, so the button opens the
/// Health app, where you change it under your picture, Apps, Legend. Amber line 002.2, his word 2026-11-06.
struct HealthAccessRow: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var status: HKAuthorizationStatus = .notDetermined
    @State private var asking = false

    private var notAsked: Bool { status == .notDetermined }
    private var on: Bool { status == .sharingAuthorized }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(notAsked ? "Not asked yet" : on ? "Saving your sets is on" : "Saving your sets is off",
                  systemImage: on ? "checkmark.circle.fill" : notAsked ? "questionmark.circle" : "xmark.circle.fill")
                .font(AppFont.bodyBold)
                .foregroundStyle(on ? Color.green : Color.secondary)
                .accessibilityIdentifier("healthStatus")
            Button { Task { await tap() } } label: {
                Text(on || notAsked ? "Access Health" : "Turn On").font(AppFont.bodyBold)
            }
            .buttonStyle(.bordered)
            .tint(ButtonBlue.text)
            .disabled(asking)
            .accessibilityIdentifier("accessHealth")
            Text(notAsked ? "Apple asks what Rep Crew Accountability may save to Health and read from it."
                          : "Opens the Health app. Tap your picture, then Apps, then \(Client.appName). Apple never tells an app whether it may read your Health data.")
                .font(AppFont.body).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .task(id: scenePhase) { if scenePhase == .active { status = HealthSets.savingStatus } }
    }

    private func tap() async {
        if notAsked {
            asking = true
            await HealthSets.ask()
            status = HealthSets.savingStatus
            asking = false
            return
        }
        if let url = URL(string: "x-apple-health://") { openURL(url) }
    }
}
#endif

#if os(iOS) || os(macOS)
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
            Text(notAsked ? "Apple asks whether Rep Crew Accountability may notify you." : Self.whereToChange)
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
        if let url = URL(string: Self.settingsAddress) { openURL(url) }
    }

    #if os(iOS)
    private static var whereToChange: String { "Opens the Settings app, under Notifications, \(Client.appName), where you can change it." }
    private static var settingsAddress: String { UIApplication.openNotificationSettingsURLString }
    #else
    // REM: amber 298: System Settings → Notifications, opened at Legend's own page.
    private static var whereToChange: String { "Opens System Settings, under Notifications, \(Client.appName), where you can change it." }
    private static var settingsAddress: String {
        "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=" + (Bundle.main.bundleIdentifier ?? "")
    }
    #endif
}
#endif
