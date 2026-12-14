//
//  MenuSystem.swift
//  Legend
//
//  Every menu, built from one catalog the Sysop can rearrange: each row's name, icon, rule, on/off and order, and
//  each menu's title and picture (Sysop Menu → Menu Editor). Renegade did this in a text editor; Legend does it on screen.
//  REM: his words, 2026-11-01: "a menu system with menu related options and settings, one swift page per menu and every
//  menu is configurable by the sysop. on renegade it was done by a text editor we will need a graphical user interface"
//  · "yes build the menu editor".
//  REM: his ruling, 2026-11-01: every tappable thing is a menu command with a rule. A row that's a Command keeps its rule in
//  Security Levels (one place); any other row keeps its own rule here.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

enum MenuID: String, CaseIterable, Identifiable {
    case home, message, doors, files, users, sysop
    var id: String { rawValue }

    /// The menus the Menu Editor lists. REM: GV-106: the Doors Menu folded into Challenges, so nothing opens it now.
    static var shown: [MenuID] { allCases.filter { $0 != .doors && !Client.hides($0) } }

    var title: String {
        switch self {
        case .home: return "Home"
        case .message: return "Message Menu"
        case .doors: return "Workouts Menu"
        case .files: return "Files Menu"
        // REM: GV-111, his word (Legend 177 TestFlight): "Users is supposed to be crew members". GV-112: "Who is on should be who is
        // REM: exercising and the last on should be last exerciser or similar". GV-114: "Head coach and crew members find and replace
        // REM: intelligently". Menu defaults only; keys, enum cases and saved names stay.
        case .users: return "Crew Members"
        case .sysop: return "Coach Mode"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .message: return "envelope.fill"
        case .doors: return "flag.checkered"
        case .files: return "books.vertical.fill"
        case .users: return "person.3.fill"
        case .sysop: return "key.fill"
        }
    }

    /// The row that opens this menu: its parent menu and the row's key. Home is a tab, so nothing opens it.
    var link: (parent: MenuID, key: String)? {
        self == .home ? nil : (.home, rawValue)
    }

    /// The glyph this menu wears when it has no picture: the same one as the row that opens it, as the Sysop set it.
    // REM: his word, 2026-11-01: "to encourage continuity glyphs used to represent the menue item are also the glyph used
    // to the image in the left of the menu title and board name. so if you have an image defined in the menu editor then
    // the menu command that links to the menu has a smaill image the size of a glyph" · "yes build it".
    @MainActor func glyph(_ menus: MenusConfig) -> String {
        guard let link, let entry = menus.config(link.parent).arranged(link.parent.items).first(where: { $0.spec.key == link.key })
        else { return icon }
        return entry.icon
    }

    var slot: BoardImageSlot {
        switch self {
        case .home: return .menuHome
        case .message: return .menuMessage
        case .doors: return .menuDoors
        case .files: return .menuFiles
        case .users: return .menuUsers
        case .sysop: return .menuSysop
        }
    }

    /// A row by key: one of this menu's own, or a copy pasted in from another menu ("users/onlineNow").
    @MainActor func spec(for key: String) -> MenuItemSpec? {
        if let own = items.first(where: { $0.key == key }) { return own }
        return MenuID.pasted(key)
    }

    /// A pasted copy: the original row from its own menu, under the copy's key, with no group of its own.
    /// REM: his words, 2026-11-02: "a bonus would be to highlight a menu option in one menu commmand c and go to another menu
    /// and press command v then rearange with the grabber to group with similar colapsable groupings".
    @MainActor static func pasted(_ key: String) -> MenuItemSpec? {
        let parts = key.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2, let from = MenuID(rawValue: parts[0]),
              var spec = from.items.first(where: { $0.key == parts[1] }) else { return nil }
        spec = MenuItemSpec(key: key, title: spec.title, icon: spec.icon, renegade: spec.renegade, command: spec.command,
                            essential: false, opens: spec.opens, group: nil, destination: spec.destination)
        return spec
    }

    /// The rows this menu offers, as Legend ships them.
    @MainActor var items: [MenuItemSpec] {
        switch self {
        case .home:
            return [
                MenuItemSpec(key: "message", title: "Message Menu", icon: "envelope.fill", renegade: "M", command: .messageMenu, opens: .menuMessage, group: "Challenges") { AnyView(MessageMenu()) },
                // REM: GV-106, his words (Legend 177 TestFlight): "doors should be renamed challenges" · "remove bords and replace it
                // REM: with challenges" · "yes fold doors into challenges". No Doors Menu row: its rows live in Challenges
                // REM: (My Week; New Challenge was already there). The Boards heading is now Challenges. Code names stay.
                // REM: amber 192, his word 2026-11-08: "challenges are separate because challenges can be made by any user"
                // — their own row, not a Door; empty rule = everyone. Amber 211: solo challenges (ChallengesScreen.swift).
                MenuItemSpec(key: "challenges", title: "Challenges", icon: "figure.strengthtraining.traditional", group: "Challenges") { AnyView(ChallengesScreen()) },
                MenuItemSpec(key: "files", title: "Files Menu", icon: "books.vertical.fill", renegade: "F", command: .filesMenu, opens: .menuFiles, group: "Challenges") { AnyView(FilesMenu()) },
                // REM: his word, 2026-11-01: "i want a link tree to be the same weight as message bses or file base menu".
                MenuItemSpec(key: "linkTree", title: "Link Tree Menu", icon: "link", command: .linkTreeMenu, group: "Challenges") { AnyView(LinkTreeMenu()) },
                // REM: his word, 2026-11-01: "build the linchpin". The network every Legend board shares; see Linchpin.swift.
                MenuItemSpec(key: "network", title: "Network", icon: "network", command: .network, group: "Community") { AnyView(NetworkScreen()) },
                MenuItemSpec(key: "users", title: "Crew Members", icon: "person.3.fill", renegade: "O", command: .usersMenu, opens: .menuUsers, group: "Community") { AnyView(UsersMenu()) },
                // REM: GV-110, his word (Legend 177 TestFlight): "the people networking with other people or teams goes here. And
                // REM: the groups menu should live here too" · 17:5x: people Network "should stay under community". Groups moved
                // REM: here from the Crew Members menu (key "conferences" kept). The people Network home (Groups, Find a Group,
                // REM: places to work out together) waits on GV-103, finalizing Groups with him.
                MenuItemSpec(key: "conferences", title: "Groups", icon: "person.3.sequence.fill", renegade: "OR", command: .conferences, group: "Community") { AnyView(ConferencesScreen()) },
                // REM: his word, 2026-11-01: "suggestion boc on the main menu" · "yes build the suggestion box". Its own
                // rule (empty = everyone), set in the Menu Editor.
                MenuItemSpec(key: "suggestionBox", title: "Suggestion Box", icon: "lightbulb.fill", group: "Community") { AnyView(SuggestionBox()) },
                // REM: the sysop's menu is its own branch (Renegade's * commands). Essential: hiding it would lock the
                // Sysop out of the Menu Editor that could bring it back.
                MenuItemSpec(key: "sysop", title: "Coach Mode", icon: "key.fill", renegade: "*", command: .sysopMenu, essential: true, opens: .menuSysop) { AnyView(SysopMenu()) },
            ]
        case .message:
            return [
                MenuItemSpec(key: "bases", title: "Message Bases", icon: "bubble.left.fill", renegade: "MA", group: "Read & Post"),
                MenuItemSpec(key: "bulletins", title: "Bulletins", icon: "exclamationmark.bubble.fill", renegade: "OS", group: "Read & Post"),
                MenuItemSpec(key: "feedback", title: "Feedback to Head Coach", icon: "envelope.fill", renegade: "OC", group: "The Head Coach"),
                // REM: his word, 2026-10-30: "i would have it off the messages menu", behind its own ACS.
                MenuItemSpec(key: "survey", title: "Survey Menu", icon: "list.bullet.clipboard.fill", command: .surveyMenu, group: "The Head Coach") { AnyView(SurveyScreen()) },
            ]
        case .doors:
            // REM: his word, 2026-10-30: "challenges are part of rep acountabilities vernacular not legend apps". Doors.
            // Quests: his "add quests to legend app" (Duolingo's Quests page as inspiration, not a copy).
            return [
                // REM: Amber 03.005 (LOCKED), his words: "they dont really play games as much as they exercise" - BBS game wording becomes exercise wording.
                MenuItemSpec(key: "doors", title: "Workouts", icon: "flag.checkered", renegade: "DD", group: "Workouts"),
                MenuItemSpec(key: "newDoor", title: "New Workout", icon: "plus.circle.fill", group: "Workouts"),
                MenuItemSpec(key: "myWeek", title: "My Week", icon: "calendar", group: "Plans") { AnyView(MyWeekScreen()) },  // amber 224
                MenuItemSpec(key: "quests", title: "Quests", icon: "rosette", group: "Plans"),
            ]
        case .files:
            return [
                MenuItemSpec(key: "areas", title: "File Areas", icon: "books.vertical.fill", renegade: "FL"),
                // REM: his media engine (2026-11-01): your own pictures, plus the Sysop's Clip Art.
                MenuItemSpec(key: "uploads", title: "My Media", icon: "photo.on.rectangle", renegade: "FL", command: .myMedia) {
                    AnyView(MediaLibraryScreen(page: "My Media", libraries: [.user, .clipArt]))
                },
            ]
        case .users:
            return [
                MenuItemSpec(key: "userList", title: "Crew List", icon: "person.text.rectangle.fill", renegade: "OU", group: "People") { AnyView(UserList()) },
                MenuItemSpec(key: "lastUsers", title: "Last Exercisers", icon: "clock.fill", renegade: "OL", group: "Who's Exercising") { AnyView(LastCallers()) },
                MenuItemSpec(key: "onlineNow", title: "Exercising Now", icon: "dot.radiowaves.left.and.right", group: "Who's Exercising") { AnyView(OnlineNow()) },
                // REM: GV-110: Groups moved to Home → Community (his word: "the groups menu should live here too").
                MenuItemSpec(key: "events", title: "Events", icon: "pin.fill") { AnyView(EventsBoard()) },
                // REM: moderators (55) can't open the Sysop Menu (250), so Callers' Media is here too, for whoever passes
                // Moderate Callers' Media.
                MenuItemSpec(key: "complaints", title: "Complaints", icon: "flag.fill", command: .moderateMedia, group: "Moderation") { AnyView(ComplaintsScreen()) },
                MenuItemSpec(key: "callersMediaUsers", title: "Crew Media", icon: "photo.badge.exclamationmark", command: .moderateMedia, group: "Moderation") { AnyView(CallersMedia()) },
            ]
        case .sysop:
            return [
                MenuItemSpec(key: "userEditor", title: "Crew Member Editor", icon: "person.3.fill", renegade: "*U", command: .userEditor, group: "Crew Members") { AnyView(UserEditor()) },
                MenuItemSpec(key: "validation", title: "Validation", icon: "person.crop.circle.badge.plus", renegade: "*S", command: .validation, group: "Crew Members") { AnyView(ValidationScreen()) },
                MenuItemSpec(key: "sysopMail", title: "Head Coach Mail", icon: "envelope.open.fill", command: .sysopMail) { AnyView(SysopMailScreen()) },
                MenuItemSpec(key: "systemInfo", title: "System Settings", icon: "character.cursor.ibeam", renegade: "*P", command: .systemInfo, group: "Board Setup") { AnyView(SystemInfoScreen()) },
                MenuItemSpec(key: "reports", title: "Reports", icon: "exclamationmark.bubble.fill", command: .reports, group: "Crew Members") { AnyView(ReportsScreen()) },
                MenuItemSpec(key: "logon", title: "Logon Sequence", icon: "door.left.hand.open", command: .logonSequence, group: "Board Setup") { AnyView(LogonSequenceEditor()) },
                MenuItemSpec(key: "securityLevels", title: "Security Levels", icon: "list.number", renegade: "*P", command: .securityLevels, group: "Board Setup") { AnyView(SecurityLevels()) },
                // REM: his word 2026-11-14: "have a sysop menu link where the head coach or coaches ... could ... place or
                // REM: remove an email address in the previously verified email addresses to blacklist or un-blacklist".
                MenuItemSpec(key: "emailBlacklist", title: "Email Blacklist", icon: "envelope.badge.shield.half.filled", command: .emailBlacklist, group: "Crew Members") { AnyView(EmailBlacklistScreen()) },
                // REM: checklist #62 (Rep Crew d8b4b28): one-way announcement to everyone; Coach Mode's own rule (250).
                MenuItemSpec(key: "announceAll", title: "Announce to All Crews", icon: "megaphone.fill", command: .sysopMenu, group: "Crew Members") { AnyView(AllCrewsAnnouncementScreen()) },
                MenuItemSpec(key: "coSysops", title: "Coaches", icon: "person.2.badge.gearshape.fill", command: .coSysops, group: "Crew Members") { AnyView(UserEditor(coSysopsOnly: true)) },
                MenuItemSpec(key: "menuEditor", title: "Menu Editor", icon: "slider.horizontal.3", renegade: "*M", command: .menuEditor, essential: true, opens: .menuEditor, group: "Menus & Media") { AnyView(MenuEditor()) },
                // REM: his media engine (2026-11-01): System Media (the board's own) and Clip Art (shared with users).
                MenuItemSpec(key: "mediaLibrary", title: "Media Library", icon: "photo.stack.fill", command: .mediaLibrary, group: "Menus & Media") {
                    AnyView(MediaLibraryScreen(page: "Media Library", libraries: [.system, .clipArt]))
                },
                // REM: his word, 2026-11-01: "a conference menu child from the sysop menu".
                MenuItemSpec(key: "conferenceEditor", title: "Conference Menu", icon: "rectangle.3.group.fill", renegade: "*R", command: .conferenceMenu, group: "Board Setup") { AnyView(ConferenceEditor()) },
                MenuItemSpec(key: "messageBaseEditor", title: "Message Base Editor", icon: "bubble.left.fill", renegade: "*B", command: .menuEditor, group: "Board Setup"),
                // REM: amber 270 (Rep Crew ef67416): the Sysop tries the board at any range's level.
                MenuItemSpec(key: "viewHomeAs", title: "View Home As", icon: "eye.fill", command: .menuEditor, group: "Menus & Media") { AnyView(ViewHomeAsScreen()) },
            ]
        }
    }
}

/// One row a menu can show. No destination = planned (Legend R&D only, his exception 2026-10-30).
struct MenuItemSpec {
    let key: String
    let title: String
    let icon: String
    var renegade = ""
    /// The command whose rule (Security Levels) decides who sees it; nil = the row's own rule.
    var command: Command? = nil
    /// Can't be switched off: it's the way back to the Menu Editor.
    var essential = false
    /// The picture of the menu this row opens: when the Sysop has set one, the row shows it, glyph-sized, for its icon.
    var opens: BoardImageSlot? = nil
    var destination: (() -> AnyView)? = nil
    /// The reveal group this row folds into; nil = always showing.
    /// REM: his feedback, build 56 (2026-11-02): "We need to organize these menu options into reveal groups so the menu
    /// doesn't get unrealistically long and scroll off the screen" · "can we group similar menu commands behind reveals on
    /// as many menue as possible to conserve iphone screen realestate?"
    var group: String? = nil

    init(key: String, title: String, icon: String, renegade: String = "", command: Command? = nil, essential: Bool = false,
         opens: BoardImageSlot? = nil, group: String? = nil, destination: (() -> AnyView)? = nil) {
        self.key = key; self.title = title; self.icon = icon; self.renegade = renegade
        self.command = command; self.essential = essential; self.opens = opens; self.group = group; self.destination = destination
    }

    var isPlanned: Bool { destination == nil }
}

/// The Sysop's changes to one row.
struct MenuItemConfig: Codable, Equatable, Identifiable {
    var key: String
    var title: String? = nil
    var icon: String? = nil
    var on = true
    var rule: String? = nil
    /// The Sysop's reveal group for this row: nil = as Legend ships it, "" = no group, a name = that group.
    /// REM: his words, 2026-11-02: "now for the menu editor can it have grabbers on each to move up or down and maybe an
    /// indent to put into a collapse?"
    var group: String? = nil
    var id: String { key }
}

/// The Sysop's changes to one menu: its title, and its rows in order.
struct MenuConfig: Codable, Equatable {
    var title: String? = nil
    var items: [MenuItemConfig] = []
    /// Rows pasted in from other menus, by copy key ("users/onlineNow"). Optional so older saved menus still read.
    var pasted: [String]? = nil

    /// Rows in the Sysop's order; any row Legend added since goes at the end, as shipped. Pasted copies count as rows.
    @MainActor func arranged(_ shipped: [MenuItemSpec]) -> [MenuEntry] {
        let specs = shipped + (pasted ?? []).compactMap(MenuID.pasted)
        var out: [MenuEntry] = []
        for item in items {
            if let spec = specs.first(where: { $0.key == item.key }) { out.append(MenuEntry(spec: spec, config: item)) }
        }
        for spec in specs where !items.contains(where: { $0.key == spec.key }) {
            out.append(MenuEntry(spec: spec, config: MenuItemConfig(key: spec.key)))
        }
        return out
    }
}

struct MenuEntry: Identifiable {
    let spec: MenuItemSpec
    let config: MenuItemConfig
    var id: String { spec.key }
    var title: String { config.title.flatMap { $0.isEmpty ? nil : $0 } ?? spec.title }
    var icon: String { config.icon.flatMap { $0.isEmpty ? nil : $0 } ?? spec.icon }
    /// The reveal group it shows in: the Sysop's choice, else Legend's; nil = always showing.
    var group: String? {
        let g = (config.group ?? spec.group ?? "").trimmingCharacters(in: .whitespaces)
        return g.isEmpty ? nil : g
    }
}

/// Every menu's settings, kept on the System record.
struct MenusConfig: Codable, Equatable {
    var menus: [String: MenuConfig] = [:]
    /// Which screens show their picture as the whole background, by key ("shuttle", later each MenuID).
    /// REM: his words, 2026-11-03: "what if we had a toggle or option for the hero image of a menu to be the menu
    /// background image?" · "i would like background images on all menus eventually the shuttle is the first one" ·
    /// "other sysops could use their bbs image as the background image". Optional so older saved menus still read.
    /// Kept here, in the menus JSON, so it needs no new field in the CloudKit schema.
    var backgrounds: [String: Bool]? = nil

    /// The Shuttle starts with its picture as the background; every other screen starts without.
    func background(_ key: String) -> Bool { backgrounds?[key] ?? (key == MenusConfig.shuttle) }
    static let shuttle = "shuttle"

    func config(_ menu: MenuID) -> MenuConfig { menus[menu.rawValue] ?? MenuConfig() }
    func title(_ menu: MenuID) -> String { config(menu).title.flatMap { $0.isEmpty ? nil : $0 } ?? menu.title }
}

/// A menu as the Sysop arranged it: its picture and title on top, then its rows in order, each behind its rule.
struct ConfiguredMenu<Top: View, Bottom: View>: View {
    @EnvironmentObject private var session: Session
    let menu: MenuID
    /// A heading over the first block of rows (Home's "My Memberships", amber 288). Nil shows none, as before.
    var firstHeading: String? = nil
    @ViewBuilder var top: Top
    /// Below every row (Home's feeds, his 11-15 hybrid: Feed folded into Home and Profile).
    @ViewBuilder var bottom: Bottom

    var body: some View {
        let menus = session.system?.menus ?? MenusConfig()
        MenuFrame(page: menus.title(menu), image: menu.slot, glyph: menu.glyph(menus)) {
            top
            let entries = menus.config(menu).arranged(menu.items).filter(shows)
            // REM: his words, 2026-11-03: "sysop menu command and the collapse all button need to go last". The Sysop
            // Menu row (when the Sysop hasn't put it in a group) follows the groups, and Collapse all ends every menu.
            let ungrouped = entries.filter { $0.group == nil }
            let first = ungrouped.filter { $0.spec.key != "sysop" }
            let last = ungrouped.filter { $0.spec.key == "sysop" }
            if !first.isEmpty {
                Section {
                    ForEach(first) { entry in row(entry) }
                } header: {
                    if let firstHeading {
                        Text(firstHeading).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                    }
                }
            }
            // Reveal groups, in the order their first row comes; tap the heading to open or close.
            let names = groupNames(entries)
            ForEach(names, id: \.self) { name in
                Section {
                    Button { toggle(name) } label: {
                        HStack {
                            Text(name).font(AppFont.bodyBold).foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: isOpen(name) ? "chevron.down" : "chevron.right").foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityLabel("\(name), \(isOpen(name) ? "open" : "closed")")
                    if isOpen(name) {
                        ForEach(entries.filter { $0.group == name }) { entry in row(entry) }
                    }
                }
            }
            if !last.isEmpty {
                Section {
                    ForEach(last) { entry in row(entry) }
                }
            }
            if names.count > 1 {
                let anyOpen = names.contains(where: isOpen)
                Section {
                    Button { setAll(names, open: !anyOpen) } label: {
                        Label(anyOpen ? "Collapse all" : "Expand all", systemImage: anyOpen ? "rectangle.compress.vertical" : "rectangle.expand.vertical")
                            .font(AppFont.body)
                    }
                }
            }
            bottom
        }
    }

    /// Groups start open; the ones you close stay closed on this device, per menu.
    /// REM: his words, 2026-11-02: "should the reveals have an expand all collapse all on each menu with normally expand all
    /// set? but persistant if collapsed?"
    @AppStorage("closedMenuGroups") private var closedGroups = ""
    private func groupKey(_ name: String) -> String { "\(menu.rawValue)/\(name)" }
    private var closedSet: [String] { closedGroups.split(separator: "|").map(String.init) }
    private func isOpen(_ name: String) -> Bool { !closedSet.contains(groupKey(name)) }
    private func toggle(_ name: String) {
        var set = closedSet
        if let i = set.firstIndex(of: groupKey(name)) { set.remove(at: i) } else { set.append(groupKey(name)) }
        closedGroups = set.joined(separator: "|")
    }
    private func setAll(_ names: [String], open: Bool) {
        let mine = Set(names.map(groupKey))
        var set = closedSet.filter { !mine.contains($0) }
        if !open { set += mine.sorted() }
        closedGroups = set.joined(separator: "|")
    }

    private func groupNames(_ entries: [MenuEntry]) -> [String] {
        var out: [String] = []
        for entry in entries { if let g = entry.group, !out.contains(g) { out.append(g) } }
        return out
    }

    @ViewBuilder private func row(_ entry: MenuEntry) -> some View {
        if let destination = entry.spec.destination {
            NavigationLink { destination() } label: {
                MenuRow(title: entry.title, icon: entry.icon, renegade: entry.spec.renegade, picture: entry.spec.opens)
            }
        } else {
            PlannedRow(title: entry.title, icon: entry.icon, renegade: entry.spec.renegade)
        }
    }

    private func shows(_ entry: MenuEntry) -> Bool { menuShows(entry, in: menu, session: session) }
}

/// Whether a menu row shows for this user — the menus and Spotlight search (SpotlightSearch.swift) ask the same thing.
@MainActor func menuShows(_ entry: MenuEntry, in menu: MenuID, session: Session) -> Bool {
    // REM: GV-108/109: switched off for the Rep Crew client (Client.swift); the Head Coach's settings for it are kept.
    if Client.hides(menu, entry.spec.key) { return false }
    guard entry.config.on || entry.spec.essential else { return false }
    if let command = entry.spec.command { return session.can(command) }
    return session.passes(entry.config.rule)
}

extension ConfiguredMenu where Bottom == EmptyView {
    init(menu: MenuID, firstHeading: String? = nil, @ViewBuilder top: () -> Top) {
        self.init(menu: menu, firstHeading: firstHeading, top: top, bottom: { EmptyView() })
    }
}

extension ConfiguredMenu where Top == EmptyView, Bottom == EmptyView {
    init(menu: MenuID) { self.init(menu: menu, top: { EmptyView() }, bottom: { EmptyView() }) }
}
