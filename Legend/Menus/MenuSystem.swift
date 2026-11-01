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

import SwiftUI

enum MenuID: String, CaseIterable, Identifiable {
    case home, message, doors, files, users, sysop
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .message: return "Message Menu"
        case .doors: return "Doors Menu"
        case .files: return "Files Menu"
        case .users: return "Users Menu"
        case .sysop: return "Sysop Menu"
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

    /// The rows this menu offers, as Legend ships them.
    @MainActor var items: [MenuItemSpec] {
        switch self {
        case .home:
            return [
                MenuItemSpec(key: "message", title: "Message Menu", icon: "envelope.fill", renegade: "M", command: .messageMenu, opens: .menuMessage) { AnyView(MessageMenu()) },
                MenuItemSpec(key: "doors", title: "Doors Menu", icon: "flag.checkered", renegade: "D", command: .doorsMenu, opens: .menuDoors) { AnyView(DoorsMenu()) },
                MenuItemSpec(key: "files", title: "Files Menu", icon: "books.vertical.fill", renegade: "F", command: .filesMenu, opens: .menuFiles) { AnyView(FilesMenu()) },
                // REM: his word, 2026-11-01: "i want a link tree to be the same weight as message bses or file base menu".
                MenuItemSpec(key: "linkTree", title: "Link Tree Menu", icon: "link", command: .linkTreeMenu) { AnyView(LinkTreeMenu()) },
                // REM: his word, 2026-11-01: "build the linchpin". The network every Legend board shares; see Linchpin.swift.
                MenuItemSpec(key: "network", title: "Network", icon: "network", command: .network) { AnyView(NetworkScreen()) },
                MenuItemSpec(key: "users", title: "Users Menu", icon: "person.3.fill", renegade: "O", command: .usersMenu, opens: .menuUsers) { AnyView(UsersMenu()) },
                // REM: his word, 2026-11-01: "suggestion boc on the main menu" · "yes build the suggestion box". Its own
                // rule (empty = everyone), set in the Menu Editor.
                MenuItemSpec(key: "suggestionBox", title: "Suggestion Box", icon: "lightbulb.fill") { AnyView(SuggestionBox()) },
                // REM: the sysop's menu is its own branch (Renegade's * commands). Essential: hiding it would lock the
                // Sysop out of the Menu Editor that could bring it back.
                MenuItemSpec(key: "sysop", title: "Sysop Menu", icon: "key.fill", renegade: "*", command: .sysopMenu, essential: true, opens: .menuSysop) { AnyView(SysopMenu()) },
            ]
        case .message:
            return [
                MenuItemSpec(key: "bases", title: "Message Bases", icon: "bubble.left.fill", renegade: "MA"),
                MenuItemSpec(key: "bulletins", title: "Bulletins", icon: "exclamationmark.bubble.fill", renegade: "OS"),
                MenuItemSpec(key: "feedback", title: "Feedback to Sysop", icon: "envelope.fill", renegade: "OC"),
                // REM: his word, 2026-10-30: "i would have it off the messages menu", behind its own ACS.
                MenuItemSpec(key: "survey", title: "Survey Menu", icon: "list.bullet.clipboard.fill", command: .surveyMenu) { AnyView(SurveyScreen()) },
            ]
        case .doors:
            // REM: his word, 2026-10-30: "challenges are part of rep acountabilities vernacular not legend apps". Doors.
            // Quests: his "add quests to legend app" (Duolingo's Quests page as inspiration, not a copy).
            return [
                MenuItemSpec(key: "doors", title: "Doors", icon: "flag.checkered", renegade: "DD"),
                MenuItemSpec(key: "newDoor", title: "New Door", icon: "plus.circle.fill"),
                MenuItemSpec(key: "myWeek", title: "My Week", icon: "calendar"),
                MenuItemSpec(key: "quests", title: "Quests", icon: "rosette"),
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
                MenuItemSpec(key: "userList", title: "User List", icon: "person.text.rectangle.fill", renegade: "OU") { AnyView(UserList()) },
                MenuItemSpec(key: "lastUsers", title: "Last Users", icon: "clock.fill", renegade: "OL"),
                MenuItemSpec(key: "conferences", title: "Conferences", icon: "person.3.sequence.fill", renegade: "OR", command: .conferences) { AnyView(ConferencesScreen()) },
                MenuItemSpec(key: "events", title: "Events", icon: "pin.fill"),
            ]
        case .sysop:
            return [
                MenuItemSpec(key: "userEditor", title: "User Editor", icon: "person.3.fill", renegade: "*U", command: .userEditor) { AnyView(UserEditor()) },
                MenuItemSpec(key: "validation", title: "Validation", icon: "person.crop.circle.badge.plus", renegade: "*S", command: .validation) { AnyView(ValidationScreen()) },
                MenuItemSpec(key: "sysopMail", title: "Sysop Mail", icon: "envelope.open.fill", command: .sysopMail) { AnyView(SysopMailScreen()) },
                MenuItemSpec(key: "systemInfo", title: "System Info", icon: "character.cursor.ibeam", renegade: "*P", command: .systemInfo) { AnyView(SystemInfoScreen()) },
                MenuItemSpec(key: "reports", title: "Reports", icon: "exclamationmark.bubble.fill", command: .reports) { AnyView(ReportsScreen()) },
                MenuItemSpec(key: "logon", title: "Logon Sequence", icon: "door.left.hand.open", command: .logonSequence) { AnyView(LogonSequenceEditor()) },
                MenuItemSpec(key: "securityLevels", title: "Security Levels", icon: "list.number", renegade: "*P", command: .securityLevels) { AnyView(SecurityLevels()) },
                MenuItemSpec(key: "coSysops", title: "Co-Sysops", icon: "person.2.badge.gearshape.fill", command: .coSysops) { AnyView(UserEditor(coSysopsOnly: true)) },
                MenuItemSpec(key: "menuEditor", title: "Menu Editor", icon: "slider.horizontal.3", renegade: "*M", command: .menuEditor, essential: true, opens: .menuEditor) { AnyView(MenuEditor()) },
                // REM: his media engine (2026-11-01): System Media (the board's own) and Clip Art (shared with users).
                MenuItemSpec(key: "mediaLibrary", title: "Media Library", icon: "photo.stack.fill", command: .mediaLibrary) {
                    AnyView(MediaLibraryScreen(page: "Media Library", libraries: [.system, .clipArt]))
                },
                // REM: his word, 2026-11-01: "a conference menu child from the sysop menu".
                MenuItemSpec(key: "conferenceEditor", title: "Conference Menu", icon: "rectangle.3.group.fill", renegade: "*R", command: .conferenceMenu) { AnyView(ConferenceEditor()) },
                MenuItemSpec(key: "messageBaseEditor", title: "Message Base Editor", icon: "bubble.left.fill", renegade: "*B", command: .menuEditor),
                MenuItemSpec(key: "viewHomeAs", title: "View Home As", icon: "eye.fill", command: .menuEditor),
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

    init(key: String, title: String, icon: String, renegade: String = "", command: Command? = nil, essential: Bool = false,
         opens: BoardImageSlot? = nil, destination: (() -> AnyView)? = nil) {
        self.key = key; self.title = title; self.icon = icon; self.renegade = renegade
        self.command = command; self.essential = essential; self.opens = opens; self.destination = destination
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
    var id: String { key }
}

/// The Sysop's changes to one menu: its title, and its rows in order.
struct MenuConfig: Codable, Equatable {
    var title: String? = nil
    var items: [MenuItemConfig] = []

    /// Rows in the Sysop's order; any row Legend added since goes at the end, as shipped.
    func arranged(_ specs: [MenuItemSpec]) -> [MenuEntry] {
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
}

/// Every menu's settings, kept on the System record.
struct MenusConfig: Codable, Equatable {
    var menus: [String: MenuConfig] = [:]

    func config(_ menu: MenuID) -> MenuConfig { menus[menu.rawValue] ?? MenuConfig() }
    func title(_ menu: MenuID) -> String { config(menu).title.flatMap { $0.isEmpty ? nil : $0 } ?? menu.title }
}

/// A menu as the Sysop arranged it: its picture and title on top, then its rows in order, each behind its rule.
struct ConfiguredMenu<Top: View>: View {
    @EnvironmentObject private var session: Session
    let menu: MenuID
    @ViewBuilder var top: Top

    var body: some View {
        let menus = session.system?.menus ?? MenusConfig()
        MenuFrame(page: menus.title(menu), image: menu.slot, glyph: menu.glyph(menus)) {
            top
            Section {
                ForEach(menus.config(menu).arranged(menu.items).filter(shows)) { entry in
                    if let destination = entry.spec.destination {
                        NavigationLink { destination() } label: {
                            MenuRow(title: entry.title, icon: entry.icon, renegade: entry.spec.renegade, picture: entry.spec.opens)
                        }
                    } else {
                        PlannedRow(title: entry.title, icon: entry.icon, renegade: entry.spec.renegade)
                    }
                }
            }
        }
    }

    private func shows(_ entry: MenuEntry) -> Bool {
        guard entry.config.on || entry.spec.essential else { return false }
        if let command = entry.spec.command { return session.can(command) }
        return session.passes(entry.config.rule)
    }
}

extension ConfiguredMenu where Top == EmptyView {
    init(menu: MenuID) { self.init(menu: menu) { EmptyView() } }
}
