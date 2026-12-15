//
//  CallerSettings.swift
//  Legend
//
//  Profile → Settings and Profile → About: the caller's own settings (the board's are in the Sysop Menu).
//  REM: his feedback, build 56 (2026-11-02): "Settings and about are dead buttons what are they supposed to do?" →
//  "i think those settings in the sysop menu are done, this is a user related settings" → "all of them, add it to the
//  checklist add incognito mode but it has to have a flag permission from the sysop OR a high enough ACS level above acs
//  60" · "that acs lefel can be changed in the security levels".
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI
#if os(iOS)
import UIKit
import UserNotifications
#endif

struct CallerSettings: View {
    @EnvironmentObject private var session: Session
    @AppStorage(MonthlyRing.goalKey) private var monthlyGoal = 0
    @AppStorage(RootTabs.startKey) private var startTab = RootTabs.lastUsed   // his word 11-28: last tab used; first launch Home (his ruling 11-14)
    @State private var handle = ""
    @State private var realName = ""
    @State private var email: String?
    @State private var callers: [String: Caller] = [:]
    @State private var working = false
    @State private var problem: String?
    @State private var followerAlerts = false
    @State private var contactAddress = ""
    /// Verify your email (amber A-118): the address to send the link to, and what happened.
    @State private var verifyAddress = ""
    @State private var verifySending = false
    @State private var verifyNote: String?

    private var alertsKey: String { "followerAlerts-\(session.myKey ?? "")" }
    private var nameEdited: Bool {
        guard let me = session.me else { return false }
        let h = handle.trimmingCharacters(in: .whitespaces), r = realName.trimmingCharacters(in: .whitespaces)
        return !h.isEmpty && !r.isEmpty && (h != me.handle || r != me.realName)
    }

    var body: some View {
        MenuFrame(page: "Settings") {
            if let me = session.me {
                Section {
                    // REM: GV-122.1 (his word 18:3x): "Not handle because thats a bbs term the client uses crew members".
                    // REM: Amber 03.011 (LOCKED), his words: "These text inputs should be title caps" (same fields as the application).
                    TextField("Crew member name", text: $handle).font(AppFont.body).capitalizeOnPhone(.words).autocorrectionDisabled()
                        .accessibilityLabel("Your crew member name")
                    TextField("Real name", text: $realName).font(AppFont.body).textContentType(.name).capitalizeOnPhone(.words)
                        .autocorrectionDisabled().accessibilityLabel("Your real name")
                    if nameEdited || working { AutosaveStatus(working: working, dirty: nameEdited) }
                    // REM: Amber 03.008 (LOCKED), his words: "Crew members should only see one unless they opt in for both".
                    Toggle(isOn: Binding(get: { me.sharesRealName },
                                         set: { on in run { try await session.setSharesRealName(on) } })) {
                        Text("Show my real name to other crew members").font(AppFont.body)
                    }
                    .accessibilityIdentifier("settingsShareRealName")
                } header: { header("Crew member name and real name") } footer: {
                    Text("Other crew members see only your user name unless you turn this on. The head coach always sees your real name.").font(AppFont.body)
                }

                Section {
                    if let email {
                        Toggle(isOn: Binding(get: { me.publicEmail != nil },
                                             set: { on in run { try await session.setPublicEmail(on ? email : nil) } })) {
                            Text("Show my email on my page").font(AppFont.body)
                        }
                        Text(email).font(AppFont.body).foregroundStyle(.secondary)
                    } else {
                        Text("Apple didn't share an email with Rep Crew Accountability, so there's none to show.")
                            .font(AppFont.body).foregroundStyle(.secondary)
                    }
                } header: { header("Email") } footer: {
                    // REM: Amber 03.020 finding 2: no "Off" caption when there is no switch to be off.
                    if email != nil { Text("Only you and the coaches see your email unless you turn this on.").font(AppFont.body) }
                }

                #if !os(tvOS)
                // REM: AMBER A-118 / CHECKLIST #45, his words: "This should say an email has been sent please verify your
                // REM: email and sign back in or contact the sysop". The link goes to the address here (Apple's, filled in,
                // REM: or one you type); tapping it marks you verified, and the next sign-in raises your level (12).
                Section {
                    if session.emailVerified {
                        Label("Your email is verified.", systemImage: "checkmark.seal.fill").font(AppFont.body)
                    } else {
                        TextField("Email address", text: $verifyAddress)
                            .font(AppFont.body)
                            .textContentType(.emailAddress)
                            .autocorrectionDisabled()
                            #if os(iOS)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            #endif
                            .accessibilityLabel("Email to verify")
                        Button(verifySending ? "Sending…" : "Verify My Email") {
                            let address = verifyAddress.trimmingCharacters(in: .whitespaces)
                            verifySending = true
                            verifyNote = nil
                            Task {
                                // His word 2026-11-14: a blacklisted email can't be verified (EmailBlacklist.swift).
                                if let info = session.system, let key = session.myKey,
                                   await EmailBlacklist.isBlocked(hash: EmailBlacklist.hash(address), info: info, myKey: key) {
                                    verifyNote = "That email can't be used here. Contact the head coach."
                                    verifySending = false
                                    return
                                }
                                switch await EmailVerification.send(to: address) {
                                case .sent:
                                    verifyNote = "An email has been sent to \(address). Please verify your email and sign back in, or contact the head coach."
                                case .failed(let why):
                                    verifyNote = why
                                }
                                verifySending = false
                            }
                        }
                        .font(AppFont.bodyBold)
                        .buttonStyle(.borderedProminent)   // Amber 03.020 finding 2: it looked like a gray hint, not a button.
                        .disabled(verifySending || !verifyAddress.contains("@"))
                        .accessibilityLabel("Verify my email")
                        if let verifyNote { Text(verifyNote).font(AppFont.body) }
                    }
                } header: { header("Verify your email") } footer: {
                    Text("A verified email moves you up a level. If your email changes, verify it again.").font(AppFont.body)
                }
                #endif

                Section {
                    TextField("Phone number or email", text: $contactAddress)
                        .font(AppFont.body)
                        .textContentType(.emailAddress)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .accessibilityLabel("Your FaceTime and iMessage address")
                    if contactAddress.trimmingCharacters(in: .whitespaces) != (me.contactAddress ?? "") {
                        Button(contactAddress.trimmingCharacters(in: .whitespaces).isEmpty ? "Take me off the directory" : "Save and list me") {
                            let text = contactAddress.trimmingCharacters(in: .whitespaces)
                            run { try await session.setContactAddress(text.isEmpty ? nil : text) }
                        }
                        .font(AppFont.bodyBold).disabled(working)
                    }
                } header: { header("FaceTime and iMessage") } footer: {
                    Text("Filled in, you're listed in Comms → Crew Contacts so crew members can FaceTime or message you. Empty, you're not listed.")
                        .font(AppFont.body)
                }

                #if !os(tvOS)
                // REM: amber A-251: a separate phone, Sysop only by default (LegendProfile.swift, Rep Crew's container).
                // REM: checklist #41 (blueprint 7.2): every coach reads it too, and a hidden email is sealed to them the same way.
                LegendPhoneSection(legendKey: me.id, coaches: session.system?.coSysops ?? [],
                                   hiddenEmail: me.publicEmail == nil ? email : nil, hiddenRealName: me.realName)
                #endif

                Section {
                    let blocked = session.blocked.sorted { (callers[$0]?.handle ?? $0) < (callers[$1]?.handle ?? $1) }
                    if blocked.isEmpty {
                        Text("You haven't blocked anyone.").font(AppFont.body).foregroundStyle(.secondary)
                    }
                    ForEach(blocked, id: \.self) { key in
                        HStack {
                            Text(callers[key]?.handle ?? "A crew member").font(AppFont.body)
                            Spacer()
                            Button("Unblock") { run { try await session.setBlocked(key, false) } }
                                .font(AppFont.bodyBold).disabled(working)
                        }
                    }
                } header: { header("Hidden crew members") } footer: {
                    Text("People you blocked. Only you see this list.").font(AppFont.body)
                }

                #if os(iOS)
                Section {
                    // REM: amber 001.2 / 002.2: you can always see it and take it back (PermissionSetup.swift).
                    NotificationAccessRow()
                    Toggle(isOn: Binding(get: { followerAlerts }, set: { on in setAlerts(on) })) {
                        Text("Tell me when someone follows me").font(AppFont.body)
                    }
                    // REM: amber 277: per-challenge and general switches (NotificationChoices.swift).
                    NavigationLink { NotificationChoicesScreen() } label: {
                        Text("Challenges and Messages").font(AppFont.body)
                    }
                } header: { header("Notifications") }
                #elseif os(macOS)
                Section {
                    // REM: amber 277, all clients equal (his word 11-08): the same switches on the Mac.
                    // REM: amber 298: and the same Access Notifications row, to see it and take it back.
                    NotificationAccessRow()
                    NavigationLink { NotificationChoicesScreen() } label: {
                        Text("Challenges and Messages").font(AppFont.body)
                    }
                } header: { header("Notifications") }
                #endif

                #if os(iOS)
                if HealthSets.available {
                    Section {
                        // REM: amber 001 / 002.2: Access Health — see it and take it back (PermissionSetup.swift).
                        HealthAccessRow()
                    } header: { header("Health") }
                }
                #endif

                #if !os(tvOS)
                // REM: amber 165 / 170: which tab Legend opens on (RootTabs.swift).
                Section {
                    Picker("Open on", selection: $startTab) {
                        Text("Last Tab Used").tag(RootTabs.lastUsed)
                        Text("Home").tag("home")
                        Text("Profile").tag("profile")
                    }
                    .font(AppFont.body)
                    .accessibilityIdentifier("openOn")
                } header: { header("Open On") }

                // REM: amber 032: daily reminders (Reminders.swift).
                RemindersSection()
                // REM: amber 228: reminders of what's left today, as often as you choose (RepReminders.swift).
                RepRemindersSection()
                // REM: amber 234: Beginner, Intermediate, Advanced — your starting league (Rewards.swift).
                FitnessLevelSection()
                #if os(iOS)
                // REM: amber 240: weight, height, body fat, resting heart rate from Health, private (BodyStats.swift).
                BodyStatsSection()
                #endif

                Section {
                    // REM: amber 003.1: the setup checklist, changeable here (ExerciseKinds.swift).
                    ExerciseKindsChecklist()
                    // REM: amber 022.2: the monthly ring's target; 0 = suggest it (last month + 1).
                    Stepper(value: $monthlyGoal, in: 0...31) {
                        Text(monthlyGoal == 0 ? "Monthly goal: suggested for you" : "Monthly goal: \(monthlyGoal) days").font(AppFont.body)
                    }
                    .accessibilityIdentifier("monthlyGoal")
                } header: { header("Exercises") } footer: {
                    Text("New Challenge offers one-tap exercises from what's on, shaped by your answers, on this device. With nothing on, it offers them all.").font(AppFont.body)
                }
                #endif

                Section {
                    if session.can(.incognito) || me.incognito {
                        Toggle(isOn: Binding(get: { me.incognito },
                                             set: { on in run { try await session.setIncognito(on) } })) {
                            Text("Incognito").font(AppFont.body)
                        }
                    } else {
                        Text("Incognito needs the head coach's permission.").font(AppFont.body).foregroundStyle(.secondary)
                    }
                } header: { header("Incognito") } footer: {
                    Text("You still show on Last Exercisers, but not on Exercising Now. The head coach, coaches and anyone the head coach allows still see you.")
                        .font(AppFont.body)
                }

                #if !os(tvOS)
                OutsideLinksSection()   // amber 289
                #endif

                if let problem { Section { Text(problem).font(AppFont.body).foregroundStyle(.red) } }
            }
        }
        .autosave(Binding(get: { [handle, realName] }, set: { handle = $0[0]; realName = $0[1] }), dirty: nameEdited) {
            working = true
            try? await session.rename(handle: handle.trimmingCharacters(in: .whitespaces), realName: realName.trimmingCharacters(in: .whitespaces))
            working = false
        }
        .task {
            handle = session.me?.handle ?? ""
            realName = session.me?.realName ?? ""
            followerAlerts = UserDefaults.standard.bool(forKey: alertsKey)
            contactAddress = session.me?.contactAddress ?? ""
            email = await Board.myEmail()
            if verifyAddress.isEmpty, let email { verifyAddress = email }
            if let all = try? await Board.allCallers() {
                callers = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            }
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
    }

    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            working = true; problem = nil
            do { try await work() } catch { problem = Board.explain(error) }
            working = false
        }
    }

    #if os(iOS)
    private func setAlerts(_ on: Bool) {
        guard let key = session.myKey else { return }
        Task {
            problem = nil
            do {
                if on {
                    let allowed = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
                    guard allowed else {
                        problem = "Notifications are off for \(Client.appName). Turn them on in the iPhone's Settings → Notifications → \(Client.appName)."
                        return
                    }
                    UIApplication.shared.registerForRemoteNotifications()
                }
                try await Board.setFollowerAlerts(on, myKey: key)
                followerAlerts = on
                UserDefaults.standard.set(on, forKey: alertsKey)
            } catch {
                problem = Board.explain(error)
            }
        }
    }
    #endif
}

/// Profile → About: which board this is, who runs it, and which build of Legend you're on.
struct AboutLegend: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var distribution = Distribution.shared

    var body: some View {
        MenuFrame(page: "About") {
            Section {
                // REM: Amber 03.019 finding 3: "This crew: Crew, Rep Crew Accountability" showed the app's name as the crew's name.
                // REM: The crew row shows only a name the head coach chose, never the app's own name.
                if let crew = session.system?.name, !crew.isEmpty, crew != System.starterName, crew != Client.appName { row("Crew", crew) }
                if let tagline = session.system?.tagline, !tagline.isEmpty { row("Motto", tagline) }
                if let sysop = session.system?.sysopName, !sysop.isEmpty { row("Head Coach", sysop) }
                if let web = session.system?.webAddress, !web.isEmpty { row("Web", web) }
            } header: { header("This crew") }
            Section {
                row("App", "Rep Crew Accountability")
                // REM: his word 2026-12-15 07:5x: "yes fix the Legend build number everywhere" — App Store copies never show build or commit.
                if !distribution.isAppStore {
                    row("Build", BuildStamp.number)
                    row("Commit", BuildStamp.commit)
                }
                NavigationLink { AgreementReadView() } label: { Text("User Agreement").font(AppFont.body) }
            } header: { header("Rep Crew Accountability") } footer: {
                Text("Daily accountability").font(AppFont.body)
            }
            // REM: amber 290 (checklist #80, Rep Crew 7d3ca92, 9e4fea5): About → Need help?, the build number above it.
            // REM: Rep Crew links its support page (fluharty.me/support/repcrew, his pick) and email. Legend has no support
            // REM: page yet; making one is a change to his website, so it's asked in OVERNIGHT-QUESTIONS and the email
            // REM: comes first. The subject carries the build and commit so nobody has to type them.
            // REM: Help with this board (rules, access) goes to its Sysop through Feedback to Sysop; this is help with the app.
            Section {
                #if os(tvOS)
                row("Email", Self.supportEmail)
                #else
                Link(destination: supportMail) {
                    Label("Email Support", systemImage: "envelope").font(AppFont.bodyBold)
                }
                .accessibilityIdentifier("emailSupport")
                #endif
            } header: { header("Need help?") } footer: {
                Text(distribution.isAppStore
                     ? "For help with the app. The app version goes with your email. For help with this crew, use Feedback to Head Coach."
                     : "For help with the app. The build number goes with your email. For help with this crew, use Feedback to Head Coach.")
                    .font(AppFont.body)
            }
        }
    }

    static let supportEmail = "michael@fluharty.com"

    private var supportMail: URL {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = Self.supportEmail
        // REM: his word 2026-12-15 07:5x: "yes fix the Legend build number everywhere" — App Store copies never show build or commit.
        // REM: App Store copies send the version people see on the App Store instead.
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let subject = distribution.isAppStore
            ? "Rep Crew Accountability \(version)"
            : "Rep Crew Accountability build \(BuildStamp.number) (\(BuildStamp.commit))"
        parts.queryItems = [URLQueryItem(name: "subject", value: subject)]
        return parts.url ?? URL(string: "mailto:\(Self.supportEmail)")!
    }

    private func header(_ text: String) -> some View {
        Text(text).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).font(AppFont.body)
            Spacer()
            Text(value).font(AppFont.body).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
    }
}
