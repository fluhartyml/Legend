//
//  Access.swift
//  Legend
//
//  Security levels 0–255 in bands the Sysop names, plus letter flags: Renegade's ACS, brought over from Rep Crew's
//  Access.swift with his word, 2026-10-30: "can you use the acs levels we had in the rep crew app?" Rep Crew's own
//  words are translated to BBS ones (Coach → Co-Sysop, Head Coach → Sysop); the numbers are Rep Crew's.
//  REM: Rep Crew, his words 2026-10-24: "a table with 0 to 255 access levels and letter flags" · "ranges set per line
//  like 0-5 new user but no application submitted 6-10 new user application not verified 11-15 verified new user and
//  so on all configurable".
//  REM: THE LOWER LEVELS ARE EARNED, not granted (Rep Crew, his words 2026-10-24: "i want the lower access levels to be
//  automatic"). In Legend so far: 0 signed in · 6 application in · 11 validated · 250 Co-Sysop · 255 Sysop.
//  A caller's level is the HIGHER of what they earned and what the Sysop set, so setting a title never holds anyone back.
//  ⚠️ The phone checks levels before showing a command. CloudKit's public database can't enforce them on its own, so,
//  as in Rep Crew, this keeps honest people on the right side.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import Foundation

struct AccessBand: Codable, Identifiable, Equatable {
    var id = UUID()
    var low: Int
    var high: Int
    var name: String

    var range: ClosedRange<Int> { min(low, high)...max(low, high) }
}

/// A menu command's ACS: the lowest level allowed in, flags it needs (all of them), flags that keep you out (any).
/// REM: Rep Crew, his words 2026-10-24: "you had to have a key flagged to use a menu command or if you had another key
/// flagged you were denied access". Legend, his words 2026-10-30: "the survey menu needs either an acs or flag
/// privelage to access".
struct CommandAccess: Codable, Equatable {
    var minLevel: Int
    var requires: [String] = []
    var blockedBy: [String] = []
    /// The written rule (AccessRule). Nil on a table saved before rules: it's built from the three fields above.
    var rule: String? = nil

    init(minLevel: Int, requires: [String] = [], blockedBy: [String] = []) {
        self.minLevel = minLevel; self.requires = requires; self.blockedBy = blockedBy
    }

    init(rule: String) { minLevel = 0; self.rule = rule }

    /// The rule as written, or the older level / needs / blocked fields said as one.
    var expression: String {
        if let rule { return rule }
        var parts: [String] = []
        if minLevel > 0 { parts.append("level \(minLevel)") }
        parts += requires
        parts += blockedBy.map { "not \($0)" }
        return parts.joined(separator: " and ")
    }

    func allows(level: Int, flags: Set<String>, zip: String? = nil) -> Bool {
        AccessRule.allows(expression, level: level, flags: flags, zip: zip)
    }
}

/// The menu commands that carry an ACS, with where each starts.
/// REM: only commands someone besides the Sysop can really use are here. Validation, Security Levels and Sysop Mail stay
/// the Sysop's alone: CloudKit counts only the Sysop's validations and table, and Sysop Mail is private to the Sysop
/// (his rule: the contact form reaches the Sysop so a Co-Sysop can't stand in its way). Offering them to a lower
/// level would be a permission that does nothing.
/// REM: his words, 2026-10-30: "in renegade every menu had an acs level or flag to designate privelages to be able to use
/// like unverified users could log in but they didnt have high enough acs to acccess files doors or message boards".
/// So every menu carries one; Messages, Doors and Files start at validated (11), the Users menu at application in (6).
/// REM: his ruling, 2026-11-01: every tappable thing is a menu command with a rule, so every Home and Sysop Menu row
/// is here. The Sysop-only ones are listed so the table is whole, but locked (see isSysopOnly).
enum Command: String, CaseIterable, Identifiable {
    case messageMenu, doorsMenu, filesMenu, linkTreeMenu, network, usersMenu, sysopMenu, userEditor, surveyMenu, conferences, myMedia, incognito, seeIncognito, teleconference, writeNotes, moderateNotes, moderateMedia, postEvents, emailBlacklist
    case validation, sysopMail, systemInfo, reports, securityLevels, coSysops, logonSequence, menuEditor, conferenceMenu, mediaLibrary
    var id: String { rawValue }

    /// The rules Security Levels lists. REM: GV-106: the Doors Menu folded into Challenges; its rule opens nothing now.
    static var shown: [Command] { allCases.filter { $0 != .doorsMenu && !Client.hides($0) } }

    /// CloudKit takes these from the Sysop alone, so a rule letting anyone else in would open a screen that can't save.
    var isSysopOnly: Bool {
        [.validation, .sysopMail, .systemInfo, .reports, .securityLevels, .coSysops, .logonSequence, .menuEditor, .conferenceMenu,
         .mediaLibrary].contains(self)
    }

    var label: String {
        switch self {
        case .messageMenu: return "Message Menu"
        // REM: Amber 03.005 (LOCKED), his words: "they dont really play games as much as they exercise" - BBS game wording becomes exercise wording.
        case .doorsMenu: return "Workouts Menu"
        case .filesMenu: return "Files Menu"
        case .linkTreeMenu: return "Link Tree Menu"
        case .network: return "Network"
        case .usersMenu: return "Crew Members"
        case .sysopMenu: return "Coach Mode"
        case .userEditor: return "Crew Member Editor"
        case .surveyMenu: return "Survey Menu"
        case .validation: return "Validation"
        case .sysopMail: return "Head Coach Mail"
        case .systemInfo: return "System Settings"
        case .reports: return "Reports"
        case .securityLevels: return "Security Levels"
        case .coSysops: return "Coaches"
        case .logonSequence: return "Logon Sequence"
        case .menuEditor: return "Menu Editor"
        case .conferences: return "Groups"
        case .conferenceMenu: return "Group Setup"
        case .myMedia: return "My Media"
        case .mediaLibrary: return "Media Library"
        case .incognito: return "Incognito"
        case .seeIncognito: return "See Incognito"
        case .teleconference: return "Live Chat"
        case .writeNotes: return "Write Community Notes"
        case .moderateNotes: return "Moderate Community Notes"
        case .moderateMedia: return "Moderate Content"
        case .postEvents: return "Post Events"
        case .emailBlacklist: return "Email Blacklist"
        }
    }

    /// Where each starts. Co-Sysops get the Sysop Menu and the User Editor (to ban); the Survey Menu is the Sysop's.
    var starter: CommandAccess {
        switch self {
        case .messageMenu, .doorsMenu, .filesMenu, .linkTreeMenu, .network, .conferences, .myMedia, .teleconference:
            return CommandAccess(minLevel: Earned.validated)
        case .usersMenu: return CommandAccess(minLevel: Earned.applied)
        // REM: his word, 2026-11-02: incognito needs "a flag permission from the sysop OR a high enough ACS level above
        // acs 60". Flag I or level 61 to start; the Sysop changes it in Security Levels.
        case .incognito: return CommandAccess(rule: "level 61 or I")
        // REM: his word, 2026-11-02: "acs 200 and above or a flag permission can see incognito users". Co-Sysops (250) pass.
        case .seeIncognito: return CommandAccess(rule: "level 200 or W")
        // REM: his word, 2026-11-02: "community notes? is that a possibility?" → "yes build it moderators too".
        // Members write and rate; Moderators (55, the starter table's band) approve or remove.
        case .writeNotes: return CommandAccess(minLevel: 16)
        // REM: 55 = moderator, the last automatic level (EarnedSteps: started their own challenge). LOCKED by him 2026-11-27
        // REM: 21:2x "yes lock 55" — opening Moderate Community Notes / Moderate Content at 55 is by design.
        case .moderateNotes: return CommandAccess(minLevel: 55)
        // REM: his feedback, build 56 (2026-11-02): "Is this where the sysop can see user's personal media like avatars and
        // banners or anything uploaded so the sysop can remove objectionable media?" Moderators too, as with notes.
        // REM: his word, 2026-11-02: "moderators should be allowed to take down objectional material by complaint of a
        // user" — so this rule also covers Complaints (reported one-liners). Label is "Moderate Content".
        case .moderateMedia: return CommandAccess(minLevel: 55)
        // REM: his word, 2026-11-02: "bring events over" (from Rep Crew). Verified callers (11) post; everyone reads.
        case .postEvents: return CommandAccess(minLevel: Earned.validated)
        case .sysopMenu, .userEditor: return CommandAccess(minLevel: Earned.coSysop)
        // REM: his word 2026-11-14: the head coach, "or coaches depending on the head coach's toggled permissions". Head
        // REM: coach only to start; lowering it to 250 in Security Levels lets the coaches in (EmailBlacklist.swift).
        case .emailBlacklist: return CommandAccess(minLevel: Earned.sysop)
        case .surveyMenu: return CommandAccess(minLevel: Earned.sysop)
        case .validation, .sysopMail, .systemInfo, .reports, .securityLevels, .coSysops, .logonSequence, .menuEditor, .conferenceMenu,
             .mediaLibrary:
            return CommandAccess(minLevel: Earned.sysop)
        }
    }
}

struct AccessTable: Codable, Equatable {
    var bands: [AccessBand]
    /// Per command (Command raw value). Missing = the command's starter. Optional so older saved tables still read.
    var commands: [String: CommandAccess]? = nil

    func access(_ command: Command) -> CommandAccess { commands?[command.rawValue] ?? command.starter }

    static let starter = AccessTable(bands: [
        AccessBand(low: 0, high: 5, name: "New crew member, no application"),
        AccessBand(low: 6, high: 10, name: "New crew member, not validated"),
        AccessBand(low: 11, high: 15, name: "Verified new crew member"),
        AccessBand(low: 16, high: 49, name: "Member"),
        AccessBand(low: 50, high: 54, name: "Message base member"),
        AccessBand(low: 55, high: 249, name: "Moderator"),
        AccessBand(low: 250, high: 254, name: "Coach"),
        AccessBand(low: 255, high: 255, name: "Head Coach"),
    ])

    func band(for level: Int) -> AccessBand? { bands.first { $0.range.contains(level) } }
    func name(for level: Int) -> String { band(for: level)?.name ?? "Level \(level)" }
}

/// What the Sysop has set for one caller. Counts only when the Sysop wrote it.
struct CallerAccess: Equatable {
    var level = 0
    var flags: [String] = []
    var title = ""
    /// Every ban made before this moment is lifted (the Sysop's pardon).
    var pardoned: Date?
}

/// A ban on a caller, made by the Sysop or a Co-Sysop. Counts only while its maker is still one of them.
struct Ban: Identifiable, Equatable {
    var id: String { caller + "-" + by }
    let caller: String
    let by: String
    let reason: String
    let made: Date?
}

/// The board's officers and table, kept on the System record that only the Sysop can write.
struct SystemInfo: Equatable {
    var sysop: String
    var coSysops: [String] = []
    var table: AccessTable = .starter
    /// System Info (Sysop Menu), Renegade's %BN, %SN and %BP. His word, 2026-10-31: %BP is the "WEb address" now.
    var name = System.starterName
    var sysopName = ""
    var webAddress = ""
    /// The Shuttle's line under the picture. Empty = Legend's own line.
    var shuttleText = ""
    /// The board's tagline or motto, shown under the board name in App Store copies.
    var tagline = ""
    /// The logon sequence: steps, order, announcements, the Sysop's screen (Sysop Menu → Logon Sequence).
    var logon = LogonSettings()
    /// Every menu's title, picture order and rows (Sysop Menu → Menu Editor).
    var menus = MenusConfig()
    /// The board's conferences, in the Sysop's order (Sysop Menu → Conference Menu).
    var conferences: [Conference] = []

    func isOfficer(_ key: String) -> Bool { key == sysop || coSysops.contains(key) }
}

/// The levels a caller earns on their own, and the Sysop's steps above them.
/// REM: his words, 2026-11-02 (Legend, after testing as a new caller): "its too constricted, we need to go over new user
/// auto validation and upgrading so they see more than one or two menu options" → "yes build it". Built on his Rep Crew
/// ruling the same day: "if you log in with apple that is verification enough to be a regular user" and the ladder
/// "verified with sign in with apple … verified email next step and verified location and email max level of a new user"
/// with "yes use 11 12 and 13". Legend can't send email yet, so 12 waits; Sysop validation now means Member (16).
enum Earned {
    static let applied = 6
    /// Application sent, signed in with Apple: verified (minimal). Opens Messages, Doors, Files and the rest.
    static let validated = 11
    /// + email verified by link (amber A-118, EmailVerification.swift).
    static let emailVerified = 12
    /// + ZIP code read from the phone's location (a typed ZIP doesn't count).
    static let located = 13
    /// The Sysop validated them, or they joined someone's challenge (checklist #52, EarnedSteps.swift): Member.
    static let member = 16
    /// Started their own challenge: the last automatic step (Rep Crew's Moderator line, EarnedSteps.swift).
    static let startedChallenge = 55
    static let coSysop = 250
    static let sysop = 255

    /// One sum for everyone (your own level, the User Editor, Conferences).
    static func level(applied: Bool, zipVerified: Bool, emailVerified: Bool = false, sysopValidated: Bool, coSysop isCo: Bool, sysop isSysop: Bool,
                      joined: Bool = false, led: Bool = false) -> Int {
        if isSysop { return sysop }
        if isCo { return coSysop }
        // REM: checklist #52 (blueprint 7.2): Rep Crew's automatic 16 and 55 (EarnedSteps.swift).
        if led { return startedChallenge }
        if sysopValidated || joined { return member }
        guard applied else { return 0 }
        // REM: A-118: email alone is 12; location (with or without email) stays 13, so no one drops a level.
        if zipVerified { return located }
        return emailVerified ? Self.emailVerified : validated
    }
}
