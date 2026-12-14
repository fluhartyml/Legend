//
//  UserAgreement.swift
//  Legend
//
//  The user agreement (EULA), brought over from Rep Crew's UserAgreement.swift (version 4) and reworded for a board.
//  REM: his words, 2026-11-02: "bring EULA over" · "in the fine print or ULA it should be mentioned that moderators and
//  sysops may or may not see past anonymous posts to maintin safety and security of the system".
//  REM: Rep Crew, his word 2026-10-25: a user agreement "they have to acknowledge after reading in order to use the app
//  and it should be for past and all future users to have to agree on". So LogonGate shows it before the Shuttle until
//  this device has agreed to the current `version`. Change the text → raise `version`, and everyone agrees again.
//  REM: "after reading": I Agree stays off until you've scrolled to the end (as in Rep Crew).
//  REM: his words, 2026-11-02: "we ar not lawers or police and we cant realistically enforce strict rules, we can only take
//  our honest best effort" → the "Our honest best effort" section. · "zero tollerance is fine we can eject anyone we want
//  to without notice they can appeal in the shutt;e menu by contacting the sysop" → Reports, removal and bans. Still version 1: no build with the agreement has shipped.
//  REM: Apple guideline 1.2 (user-generated content). Wording drafted by Claude for him to review; it is not a lawyer's text.

import SwiftUI

enum UserAgreement {
    /// REM: version 2 (2026-11-02, after builds 58/60 shipped v1): adds the Sysop Log line to Your privacy, so everyone
    /// agrees again.
    /// REM: version 3 (2026-11-03), his wording: "lets not confuse LEGEND with Legend APP  Legend APP is a network of
    /// Bulletin Board Systems" · "Sysop on the Shuttle Login Menu" · "never your exact GPS (or geo) location" ·
    /// "(useage Data such as mut not limited to Logons, the pages you open, . . . post, say, or do) written to Legend APP
    /// system's Sysop Logs".
    /// REM: version 4 (2026-11-10 19:0x), his word: "yes reword it to head coach and coach" — Sysop → Head Coach,
    /// Co-Sysops → Coaches, Sysop Logs → Head Coach Log (the GV-125 name), Contact the Sysop → Contact the Head Coach
    /// (the button's own label). Raised so everyone agrees again. "users" left as is: he named only these two.
    /// REM: version 5 (2026-11-11 08:5x), his word: "the EULA needs to be intellegently updaated to say RepCrew Accountabilty
    /// and remove Legend APP". The Rep Crew client gets its own wording (no BBS talk); Legend's v4 text is kept below for
    /// when Client.isRepCrew is off. Raised because the agreement's own Changes section promises a re-read on any change.
    /// REM: version 6 (2026-12-13, Amber 03.005, LOCKED): his Nov 10 names carried through, "Users become Crew Members" (GV-114),
    /// REM: so the Rep Crew text says "crew members" where it said "users". Raised so everyone agrees again, as Changes promises.
    /// REM: version 7 (2026-12-13, Amber 03.008, LOCKED): Your privacy now says the real name is private unless you share it.
    /// REM: version 8 (2026-12-14, Amber 03.013, LOCKED): Your privacy says where the What do you enjoy? answers are kept.
    static let version = 8
    static let storageKey = "agreementVersion"

    /// The app's formal name, underlined and never split across lines (Rep Crew, his "yes build it", 2026-10-26).
    static var formalName: String { Client.isRepCrew ? "Rep Crew Accountability" : "Legend APP" }
    static let eulaLine = "End User License Agreement (EULA)"

    /// REM: Amber 03.009 (LOCKED), Michael's Dec 13 screenshot: "Every Rep Crew Accountability is underlined like a link".
    /// REM: Underlines mean links in iOS, so the app's name is plain text now. It still never splits across lines.
    static func styled(_ text: String) -> AttributedString {
        let whole = formalName.replacingOccurrences(of: " ", with: "\u{00A0}")
        return AttributedString(text.replacingOccurrences(of: formalName, with: whole))
    }

    static var sections: [(heading: String, body: String)] { Client.isRepCrew ? repCrewSections : legendSections }

    /// The Rep Crew client's agreement: same promises as Legend's, in the app's own words.
    static let repCrewSections: [(heading: String, body: String)] = [
        ("Using Rep Crew Accountability",
         "Rep Crew Accountability is a fitness accountability app: each crew is run by its Head Coach, with Coaches and moderators. By tapping I Agree, you agree to everything below. If you do not agree, please uninstall and discontinue use of Rep Crew Accountability."),
        ("Respect other crew members",
         "No nudity or sexual content, no harassment, bullying, threats, hate or violence, and no spam. There is zero tolerance for objectionable content or abusive behavior."),
        ("What you post",
         "Other crew members see the posts, messages, pictures, notes and profile you share, as your settings allow. Post only what you have the right to share, and only pictures of people who said yes. You can delete what you posted."),
        ("Anonymous posts and community notes",
         "Some things you write, like community notes, are anonymous to other crew members. They are not anonymous to the Head Coach, Coaches and moderators: to keep Rep Crew Accountability and its affiliates safe for all crew members, they may see who wrote anything posted anonymously."),
        ("Reports, removal and bans",
         "You can report anything and block anyone. The Head Coach, Coaches and moderators can remove posts and notes, and anyone can be removed or banned from the app at any time, without notice. To appeal, use Contact the Head Coach on the sign-in screen."),
        ("Our honest best effort",
         "The Head Coach, Coaches and moderators are people, not lawyers or police. They can't see everything or promise that every rule is always enforced, and they don't review every post. They make an honest best effort to keep the app safe. If something worries you, report it, block the person, or contact the Head Coach."),
        ("Your privacy",
         "Your real name, email, phone number and location stay private unless you choose to show them in Settings; the Head Coach and Coaches can see your real name to check your application. Only your ZIP code is kept, never your exact GPS (or geo) location. Your answers to the What do you enjoy? questions stay on your device unless the Head Coach puts that survey to use for your crew; then, like any survey, the answers are kept with your account for the Head Coach and Coaches to read. Usage data (such as, but not limited to, logons, the pages you open, and what you post, say or do) is written to the Head Coach Log, which the Head Coach can read."),
        ("Apple's terms",
         "Apple's standard license agreement for apps from the App Store also applies."),
        ("Changes",
         "When this agreement changes, you'll be asked to read and agree to it again."),
    ]

    /// Legend's agreement (v4 wording), for when the Rep Crew client is switched off.
    static let legendSections: [(heading: String, body: String)] = [
        ("Using Legend APP",
         "Legend APP is a network of Bulletin Board Systems: each board is run by its Head Coach, with Coaches and moderators. By tapping I Agree, you agree to everything below. If you do not agree, please uninstall and discontinue use of Legend APP."),
        ("Respect other users",
         "No nudity or sexual content, no harassment, bullying, threats, hate or violence, and no spam. There is zero tolerance for objectionable content or abusive behavior."),
        ("What you post",
         "Other users see the posts, messages, pictures, notes and profile you share, as your settings allow. Post only what you have the right to share, and only pictures of people who said yes. You can delete what you posted."),
        ("Anonymous posts and community notes",
         "Some things you write, like community notes, are anonymous to other users. They are not anonymous to the board's Head Coach, Coaches and moderators: to keep the Legend system and its affiliates safe for all crew members, they may see who wrote anything posted anonymously."),
        // REM: amber 155, his feedback on build 65 (2026-11-02): "To keep board safe should be legend system and affiliates
        // REM: safe for all users." Was "to keep the board safe and secure".
        ("Reports, removal and bans",
         "You can report anything and block anyone. The Head Coach, Coaches and moderators can remove posts and notes, and anyone can be removed or banned from the board at any time, without notice. To appeal, use Contact the Head Coach on the Shuttle Login Menu."),
        ("Our honest best effort",
         "The Head Coach, Coaches and moderators are people, not lawyers or police. They can't see everything or promise that every rule is always enforced, and they don't review every post. They make an honest best effort to keep the board safe. If something worries you, report it, block the person, or contact the Head Coach."),
        ("Your privacy",
         "Your real name, email, phone number and location stay private unless you choose to show them in Settings; the Head Coach and Coaches can see your real name to check your application. Only your ZIP code is kept, never your exact GPS (or geo) location. Your answers to the What do you enjoy? questions stay on your device unless the Head Coach puts that survey to use for your crew; then, like any survey, the answers are kept with your account for the Head Coach and Coaches to read. Usage data (such as, but not limited to, logons, the pages you open, and what you post, say or do) is written to the Legend APP system's Head Coach Log, which the Head Coach can read, as on the BBSes of old."),
        ("Apple's terms",
         "Apple's standard license agreement for apps from the App Store also applies."),
        ("Changes",
         "When this agreement changes, you'll be asked to read and agree to it again."),
    ]
}

/// The text, for the agreement screen and About.
struct AgreementText: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(UserAgreement.eulaLine).font(AppFont.bodyBold).tvReadable()
            ForEach(UserAgreement.sections, id: \.heading) { section in
                VStack(alignment: .leading, spacing: 6) {
                    Text(UserAgreement.styled(section.heading)).font(AppFont.heading).fixedSize(horizontal: false, vertical: true)
                    Text(UserAgreement.styled(section.body)).font(AppFont.body).fixedSize(horizontal: false, vertical: true)
                }
                .tvReadable()
            }
            Text("Version \(UserAgreement.version)").font(AppFont.body).foregroundStyle(.secondary).tvReadable()
        }
    }
}

// REM  APPLE TV WITH ANY REMOTE — his report, 2026-11-03: "i am stuck on the user agreement because i dont use an apple
// REM  branded remote so i dont have swipe, i only have up down forward bach and center IR". On tvOS a ScrollView moves only
// REM  by focus, and plain text can't take focus — so arrows had nothing to land on, the page never scrolled, and I Agree
// REM  stayed locked. Each block of the agreement takes focus on tvOS (lit when focused): ▼ steps through it, the page
// REM  scrolls with it, and reaching the end unlocks I Agree. Works with arrow-only (IR) remotes; other platforms unchanged.
extension View {
    @ViewBuilder func tvReadable() -> some View {
        #if os(tvOS)
        modifier(TVReadable())
        #else
        self
        #endif
    }
}

#if os(tvOS)
/// A block of text the remote can land on, so arrows scroll the page.
struct TVReadable: ViewModifier {
    @FocusState private var focused: Bool
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(focused ? Color.white.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 12))
            .focusable()
            .focused($focused)
            .animation(.easeOut(duration: 0.15), value: focused)
    }
}
#endif

/// Full screen, before the Shuttle.
struct UserAgreementView: View {
    @AppStorage(UserAgreement.storageKey) private var agreed = 0
    @State private var readToEnd = false

    var body: some View {
        NavigationStack {
            ScrollView {
                // Lazy, so the marker at the end appears only when it's scrolled onto the screen.
                LazyVStack(alignment: .leading, spacing: 20) {
                    Text(UserAgreement.styled("Please read this before using \(UserAgreement.formalName).")).font(AppFont.body).tvReadable()
                    AgreementText()
                    Color.clear.frame(height: 1).onAppear { readToEnd = true }
                }
                .padding()
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    // REM: Amber 03.009 (LOCKED): "The I Agree button is dark on dark and nearly invisible". Apple's standard
                    // REM: prominent button in the app's accent color, in its standard dimmed look until the end is reached.
                    Button { agreed = UserAgreement.version } label: {
                        Text("I Agree").font(AppFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!readToEnd)
                    if !readToEnd {
                        Text("Scroll to the end to agree.").font(AppFont.body).foregroundStyle(.secondary)
                    }
                }
                .padding()
                .background(.regularMaterial)
            }
            // REM: Amber 03.009 (LOCKED): the title "User Agreem…" was cut off, so a short one that never truncates.
            .navigationTitle("Agreement")
        }
    }
}

/// About → User Agreement, to read it again.
struct AgreementReadView: View {
    var body: some View {
        ScrollView { AgreementText().padding() }
            .navigationTitle("Agreement")
    }
}
