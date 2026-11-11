//
//  MenuEditor.swift
//  Legend
//
//  Sysop Menu → Menu Editor: every menu, and one page per menu where the Sysop sets its picture, its title and its
//  rows (name, icon, who sees it, on/off) in any order.
//  REM: his words, 2026-11-01: "one swift page per menu and every menu is configurable by the sysop" · "we will need a
//  graphical user interface" · "yes build the menu editor". The Menu Editor wears his monitor picture (Image Playground,
//  byte for byte), swappable like every picture.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

struct MenuEditor: View {
    @EnvironmentObject private var session: Session

    var body: some View {
        MenuFrame(page: "Menu Editor", image: .menuEditor, placeholder: true) {
            if !session.isSysop {
                Section { Text("Only the head coach edits the menus.").font(AppFont.body) }
            } else {
                Section {
                    ForEach(MenuID.shown) { menu in
                        NavigationLink { MenuPageEditor(menu: menu) } label: {
                            MenuRow(title: (session.system?.menus ?? MenusConfig()).title(menu),
                                    icon: menu.glyph(session.system?.menus ?? MenusConfig()), picture: menu.slot)
                        }
                    }
                } header: {
                    Text("Menus").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                } footer: {
                    Text("Open a menu to set its picture, its title and its rows.").font(AppFont.body)
                }
                BoardImagePicker(slot: .menuEditor)
            }
        }
    }
}

/// One menu's page: picture, title, rows in order.
struct MenuPageEditor: View {
    @EnvironmentObject private var session: Session
    let menu: MenuID
    @State private var config = MenuConfig()
    @State private var table = AccessTable.starter
    @State private var loaded = false
    @State private var working = false
    @State private var note: String?
    @State private var problem: String?
    @ObservedObject private var clipboard = MenuClipboard.shared

    var body: some View {
        MenuFrame(page: menu.title, image: menu.slot, glyph: menu.glyph(session.system?.menus ?? MenusConfig()), placeholder: true) {
            BoardImagePicker(slot: menu.slot)
            Section {
                TextField(menu.title, text: Binding(get: { config.title ?? "" }, set: { config.title = $0.isEmpty ? nil : $0 }))
                    .font(AppFont.body)
            } header: {
                heading("Title")
            } footer: {
                Text("Shown under the system name. Left blank, it's \(menu.title).").font(AppFont.body)
            }
            Section {
                ForEach($config.items) { $item in
                    // REM: GV-108/109: rows off for the Rep Crew client aren't listed; their saved settings stay as they are.
                    if !Client.hides(menu, item.key), let spec = menu.spec(for: item.key) {
                        let index = config.items.firstIndex(where: { $0.key == item.key }) ?? 0
                        ItemEditor(item: $item, spec: spec, table: $table,
                                   groupAbove: groupAbove(index),
                                   copy: { MenuClipboard.shared.key = item.key.contains("/") ? item.key : "\(menu.rawValue)/\(item.key)" },
                                   removeCopy: item.key.contains("/") ? { removePasted(item.key) } : nil,
                                   moveUp: index > 0 ? { config.items.swapAt(index, index - 1) } : nil,
                                   moveDown: index < config.items.count - 1 ? { config.items.swapAt(index, index + 1) } : nil)
                    }
                }
                .onMove { config.items.move(fromOffsets: $0, toOffset: $1) }
                if let key = clipboard.key, canPaste(key) {
                    Button { paste(key) } label: {
                        Label("Paste \(MenuID.pasted(key)?.title ?? "row") here", systemImage: "doc.on.clipboard")
                            .font(AppFont.bodyBold)
                    }
                    #if os(macOS)
                    .keyboardShortcut("v", modifiers: [.command, .shift])
                    #endif
                }
            } header: {
                heading("Rows, in order")
            } footer: {
                Text("Drag a row by its grabber, or use the up and down arrows, to change the order. Indent puts a row into the reveal group above it; type a new name to start a group. Outdent takes it out. Icons are SF Symbol names, like star.fill.")
                    .font(AppFont.body)
            }
            Section {
                AutosaveStatus(working: working, dirty: changed, ready: !hasBadRule, notReady: "Not saved: fix the rule marked in red.")
            } footer: {
                if let problem {
                    Text(problem).font(AppFont.body).foregroundStyle(.red)
                }
            }
        }
        #if os(iOS)
        // REM: grabbers show only in edit mode, so this page is always in it.
        .environment(\.editMode, .constant(.active))
        #endif
        .autosave(Binding(get: { MenuDraft(config: config, table: table) }, set: { config = $0.config; table = $0.table }),
                  dirty: loaded && changed, ready: !hasBadRule) { await save() }
        .onAppear {
            guard !loaded else { return }
            config = (session.system?.menus ?? MenusConfig()).config(menu)
            config.items = config.arranged(menu.items).map(\.config)
            table = session.table
            loaded = true
        }
    }

    /// A copy can go into any menu except the one it came from, once.
    private func canPaste(_ key: String) -> Bool {
        guard MenuID.pasted(key) != nil, !key.hasPrefix("\(menu.rawValue)/") else { return false }
        return !config.items.contains { $0.key == key }
    }

    private func paste(_ key: String) {
        config.pasted = (config.pasted ?? []) + [key]
        config.items.append(MenuItemConfig(key: key))
        note = "Pasted at the bottom. Move it with the arrows or grabber, and Indent it into a group."
    }

    private func removePasted(_ key: String) {
        config.pasted?.removeAll { $0 == key }
        if config.pasted?.isEmpty == true { config.pasted = nil }
        config.items.removeAll { $0.key == key }
    }

    /// The nearest reveal group above this row, for Indent.
    private func groupAbove(_ index: Int) -> String? {
        guard index > 0 else { return nil }
        for i in stride(from: index - 1, through: 0, by: -1) {
            let item = config.items[i]
            let spec = menu.spec(for: item.key)
            let g = (item.group ?? spec?.group ?? "").trimmingCharacters(in: .whitespaces)
            if !g.isEmpty { return g }
        }
        return nil
    }

    private func heading(_ words: String) -> some View {
        Text(words).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
    }

    private var saved: MenuConfig {
        var saved = (session.system?.menus ?? MenusConfig()).config(menu)
        saved.items = saved.arranged(menu.items).map(\.config)
        return saved
    }

    private var changed: Bool { config != saved || table != session.table }

    private var hasBadRule: Bool {
        config.items.contains { AccessRule.problem($0.rule ?? "") != nil }
            || Command.allCases.contains { AccessRule.problem(table.access($0).expression) != nil }
    }

    private func save() async {
        guard var info = session.system else { return }
        working = true
        problem = nil
        note = nil
        do {
            info.menus.menus[menu.rawValue] = config
            try await Board.saveMenus(info.menus)
            if table != info.table {
                info.table = table
                try await Board.saveSystemInfo(info)
            }
            session.systemChanged(info)
            note = "Saved for the whole system."
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }
}

/// One row: on/off, name, icon, and who sees it.
private struct ItemEditor: View {
    @Binding var item: MenuItemConfig
    let spec: MenuItemSpec
    @Binding var table: AccessTable
    let groupAbove: String?
    var copy: () -> Void
    var removeCopy: (() -> Void)?
    var moveUp: (() -> Void)?
    var moveDown: (() -> Void)?

    private var group: String {
        (item.group ?? spec.group ?? "").trimmingCharacters(in: .whitespaces)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 18) {
                Button { moveUp?() } label: { Image(systemName: "arrow.up") }.disabled(moveUp == nil).accessibilityLabel("Move up")
                Button { moveDown?() } label: { Image(systemName: "arrow.down") }.disabled(moveDown == nil).accessibilityLabel("Move down")
                Button { item.group = groupAbove ?? (group.isEmpty ? "New Group" : group) } label: {
                    Image(systemName: "increase.indent")
                }
                .disabled(!group.isEmpty && group == groupAbove)
                .accessibilityLabel("Indent into a reveal group")
                Button { item.group = "" } label: { Image(systemName: "decrease.indent") }
                    .disabled(group.isEmpty)
                    .accessibilityLabel("Outdent, out of its group")
                Button { copy() } label: { Image(systemName: "doc.on.doc") }.accessibilityLabel("Copy row")
                if let removeCopy {
                    Button(role: .destructive) { removeCopy() } label: { Image(systemName: "trash") }.accessibilityLabel("Remove this copy")
                }
                Spacer()
                if !group.isEmpty { Text("In \(group)").font(AppFont.body).foregroundStyle(.secondary) }
            }
            .buttonStyle(.borderless)
            .font(AppFont.heading)
            if !group.isEmpty {
                TextField("Reveal group name", text: Binding(get: { group }, set: { item.group = $0 }))
                    .font(AppFont.body)
            }
            Toggle(isOn: $item.on) {
                HStack(spacing: 14) {
                    Image(systemName: item.icon.flatMap { $0.isEmpty ? nil : $0 } ?? spec.icon)
                        .font(AppFont.heading).frame(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title.flatMap { $0.isEmpty ? nil : $0 } ?? spec.title).font(AppFont.bodyBold)
                        if spec.isPlanned {
                            Text("Planned: not built yet").font(AppFont.body).foregroundStyle(.secondary)
                        }
                        if item.key.contains("/") {
                            Text("Copy pasted from the \(MenuID(rawValue: String(item.key.split(separator: "/")[0]))?.title ?? "other menu")")
                                .font(AppFont.body).foregroundStyle(.secondary)
                        }
                        if spec.essential {
                            Text("Always on: it's the way back to the Menu Editor").font(AppFont.body).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .disabled(spec.essential)
            TextField("Name: \(spec.title)", text: Binding(get: { item.title ?? "" }, set: { item.title = $0.isEmpty ? nil : $0 }))
                .font(AppFont.body)
            TextField("Icon: \(spec.icon)", text: Binding(get: { item.icon ?? "" }, set: { item.icon = $0.isEmpty ? nil : $0 }))
                .font(AppFont.body)
                .monospaced()
                .capitalizeOnPhone(.never)
                .autocorrectionDisabled()
            if let command = spec.command {
                if command.isSysopOnly {
                    Text("Who sees it: the head coach only").font(AppFont.body).foregroundStyle(.secondary)
                } else {
                    // REM: a command's rule lives in Security Levels; editing it here edits it there (one place).
                    RuleField(title: "Who sees it (empty = everyone)", rule: Binding(
                        get: { table.access(command).expression },
                        set: { value in
                            guard value != table.access(command).expression else { return }
                            var commands = table.commands ?? [:]
                            commands[command.rawValue] = CommandAccess(rule: value)
                            table.commands = commands
                        }))
                }
            } else {
                RuleField(title: "Who sees it (empty = everyone)", rule: Binding(
                    get: { item.rule ?? "" },
                    set: { item.rule = $0.isEmpty ? nil : $0 }))
            }
        }
        .padding(.vertical, 4)
        .padding(.leading, group.isEmpty ? 0 : 24)
    }
}

/// Menu Editor's clipboard: the row last copied, kept while Legend is open.
@MainActor final class MenuClipboard: ObservableObject {
    static let shared = MenuClipboard()
    @Published var key: String?
}

/// What the Menu Editor autosaves: the menu's rows and the Security Levels table its rules live in.
private struct MenuDraft: Equatable {
    var config: MenuConfig
    var table: AccessTable
}
