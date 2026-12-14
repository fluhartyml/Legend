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

/// REM: Amber 03.012 (LOCKED), his words: "The next screen the what you like probably needs refinement" and "what about a third
/// REM: screen?" then "lock that in". One thing per screen: (1) Notifications, (2) Apple Health, (3) What do you enjoy?
/// REM: Each has a short heading, one or two sentences, a standard prominent Allow (Continue on the third) and a plain Not Now.
/// REM: The HIG favors explaining one permission at a time, right before the system asks.
struct PermissionSetupView: View {
    @AppStorage(PermissionSetup.doneKey) private var done = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var health: HKAuthorizationStatus = .notDetermined
    @State private var asking = false
    private enum Step { case notifications, health, enjoy }
    @State private var step: Step = .notifications

    var body: some View {
        Group {
            switch step {
            case .notifications: notificationsPage
            case .health: healthPage
            case .enjoy: enjoyPage
            }
        }
        .disabled(asking)
        // Back from Settings: show what changed there.
        .task(id: scenePhase) { if scenePhase == .active { await refresh() } }
    }

    private func advance(from: Step) {
        switch from {
        case .notifications: step = HealthSets.available ? .health : .enjoy
        case .health: step = .enjoy
        case .enjoy: done = true
        }
    }

    private var notificationsPage: some View {
        let undecided = status == .notDetermined
        return SetupPage(icon: "bell.badge.fill", title: "Notifications",
                         text: "Lets Rep Crew Accountability tell you on your lock screen when something happens for you, like a new follower. You can change this later in Settings.",
                         primary: undecided ? "Allow" : "Continue",
                         primaryID: undecided ? "allowNotifications" : "continueNotifications",
                         primaryAction: {
                             guard undecided else { advance(from: .notifications); return }
                             Task { asking = true; await PermissionSetup.askNotifications(); await refresh(); asking = false; advance(from: .notifications) }
                         },
                         notNowID: "notNowNotifications",
                         showsNotNow: undecided,
                         notNow: { advance(from: .notifications) }) {
            if PermissionSetup.isOn(status) {
                Label("On", systemImage: "checkmark.circle.fill").font(AppFont.bodyBold).foregroundStyle(.green)
            } else if !undecided {
                Label("Notifications are off", systemImage: "xmark.circle.fill").font(AppFont.body).foregroundStyle(.secondary)
                Button("Turn On") { open() }.font(AppFont.bodyBold).buttonStyle(.bordered)
            }
        }
    }

    /// Apple tells an app only whether it may SAVE to Health, so the check mark is for saving, and the note says so plainly
    /// about reading rather than show a check mark that might be false (amber line 001).
    private var healthPage: some View {
        let undecided = health == .notDetermined
        return SetupPage(icon: "heart.fill", title: "Apple Health",
                         text: "Saves each set you time in a challenge as a workout, and checks your workouts so one done with another app isn't saved twice. You can change this later in Settings.",
                         primary: undecided ? "Allow" : "Continue",
                         primaryID: undecided ? "allowHealth" : "continueHealth",
                         primaryAction: {
                             guard undecided else { advance(from: .health); return }
                             Task { asking = true; await HealthSets.ask(); await refresh(); asking = false; advance(from: .health) }
                         },
                         notNowID: "notNowHealth",
                         showsNotNow: undecided,
                         notNow: { advance(from: .health) }) {
            switch health {
            case .notDetermined:
                EmptyView()
            case .sharingAuthorized:
                Label("Saving your sets is on", systemImage: "checkmark.circle.fill").font(AppFont.bodyBold).foregroundStyle(.green)
            default:
                Label("Saving your sets is off. Turn it on in the Health app, your picture, Apps, \(Client.appName).", systemImage: "xmark.circle.fill")
                    .font(AppFont.body).foregroundStyle(.secondary)
            }
            if !undecided {
                Text("Apple doesn't tell any app whether it may read your Health data, to protect your privacy.")
                    .font(AppFont.body).foregroundStyle(.secondary)
            }
        }
    }

    // REM: amber 003: pick what you do. Changeable in Settings → Exercises.
    // REM: LF-003, his words: "What do you do? It's not a job application. What are your interests or what can
    // REM: rep crew accountability do to assist your health journey" · "a grandma mall walker would be scared
    // REM: away from the app". Asked as interests, warmly, every pace welcome; the questions open under each pick.
    // REM: Amber 03.012: Apple's standard grouped list, one section, one short footer, each row a label with its icon and a switch.
    // REM: Amber 03.013 (LOCKED), his words: "yes but we provide the first new crew member survey the head coach either uses
    // REM: it or modifys it" and "031 lock it". This screen runs the survey engine: one question per screen, standard rows
    // REM: with a check mark, Continue and Not Now at the bottom. The checklist stays in Settings, Exercises.
    private var enjoyPage: some View {
        EnjoyStep { advance(from: .enjoy) }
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

/// "What do you enjoy?" as the survey engine runs it (amber 03.013). Answers go to this device; a Head Coach's own survey is
/// also kept with the account, like any survey.
private struct EnjoyStep: View {
    @EnvironmentObject private var session: Session
    let finished: () -> Void
    @State private var loaded: (id: UUID, survey: Survey, fromLibrary: Bool)?

    var body: some View {
        NavigationStack {
            if let loaded {
                SurveyRunner(survey: loaded.survey, standard: true) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("What do you enjoy?").font(AppFont.title).accessibilityAddTraits(.isHeader)
                        Text("Turn on anything you like or want to try. You can change this later in Settings.").font(AppFont.body)
                    }
                } onFinish: { result in
                    EnjoySurvey.apply(result)
                    if loaded.fromLibrary { Task { try? await session.recordSurvey(result, id: loaded.id) } }
                    finished()
                }
            } else {
                ProgressView()
            }
        }
        .task { if loaded == nil { loaded = await session.enjoySurvey() } }
    }
}

/// One permission screen: an icon, a short heading, one or two sentences, a standard prominent button and a plain Not Now.
private struct SetupPage<Extra: View>: View {
    let icon: String
    let title: String
    let text: String
    let primary: String
    let primaryID: String
    let primaryAction: () -> Void
    let notNowID: String
    let showsNotNow: Bool
    let notNow: () -> Void
    @ViewBuilder let extra: Extra

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Image(systemName: icon).font(.largeTitle).foregroundStyle(.tint).accessibilityHidden(true)
                    Text(title).font(AppFont.title).accessibilityAddTraits(.isHeader)
                    Text(text).font(AppFont.body).fixedSize(horizontal: false, vertical: true)
                    extra
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(spacing: 8) {
                Button(action: primaryAction) {
                    Text(primary).font(AppFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier(primaryID)
                if showsNotNow {
                    Button("Not Now", action: notNow).font(AppFont.body).accessibilityIdentifier(notNowID)
                }
            }
            .padding()
        }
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
                Text(on || notAsked ? "Access Health" : "Open Health")   // Amber 03.020 finding 8.font(AppFont.bodyBold)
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
                Text(on || notAsked ? "Access Notifications" : "Open Settings")   // Amber 03.020 finding 8.font(AppFont.bodyBold)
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
