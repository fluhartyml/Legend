//
//  MenuEditor.swift
//  Legend
//
//  Sysop Menu → Menu Editor: every menu, and one page per menu where the Sysop sets its picture, its title and its
//  rows (name, icon, who sees it, on/off) in any order.
//  REM: his words, 2026-11-01: "one swift page per menu and every menu is configurable by the sysop" · "we will need a
//  graphical user interface" · "yes build the menu editor". The Menu Editor wears his monitor picture (Image Playground,
//  byte for byte), swappable like every picture.

import SwiftUI

struct MenuEditor: View {
    @EnvironmentObject private var session: Session

    var body: some View {
        MenuFrame(page: "Menu Editor", image: .menuEditor, placeholder: true) {
            if !session.isSysop {
                Section { Text("Only the Sysop edits the menus.").font(AppFont.body) }
            } else {
                Section {
                    ForEach(MenuID.allCases) { menu in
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
                    if let spec = menu.items.first(where: { $0.key == item.key }) {
                        ItemEditor(item: $item, spec: spec, table: $table)
                    }
                }
                .onMove { config.items.move(fromOffsets: $0, toOffset: $1) }
            } header: {
                heading("Rows, in order")
            } footer: {
                Text("Drag a row by its grabber to change the order. Icons are SF Symbol names, like star.fill.").font(AppFont.body)
            }
            Section {
                Button { Task { await save() } } label: {
                    HStack {
                        Text("Save").font(AppFont.bodyBold)
                        Spacer()
                        if working { ProgressView() }
                    }
                }
                .disabled(working || !changed || hasBadRule)
            } footer: {
                if let problem {
                    Text(problem).font(AppFont.body).foregroundStyle(.red)
                } else if hasBadRule {
                    Text("Fix the rule marked in red first.").font(AppFont.body)
                } else if let note {
                    Text(note).font(AppFont.body)
                }
            }
        }
        #if os(iOS)
        // REM: grabbers show only in edit mode, so this page is always in it.
        .environment(\.editMode, .constant(.active))
        #endif
        .onAppear {
            guard !loaded else { return }
            config = (session.system?.menus ?? MenusConfig()).config(menu)
            config.items = config.arranged(menu.items).map(\.config)
            table = session.table
            loaded = true
        }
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

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $item.on) {
                HStack(spacing: 14) {
                    Image(systemName: item.icon.flatMap { $0.isEmpty ? nil : $0 } ?? spec.icon)
                        .font(AppFont.heading).frame(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title.flatMap { $0.isEmpty ? nil : $0 } ?? spec.title).font(AppFont.bodyBold)
                        if spec.isPlanned {
                            Text("Planned: not built yet").font(AppFont.body).foregroundStyle(.secondary)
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
                    Text("Who sees it: the Sysop only").font(AppFont.body).foregroundStyle(.secondary)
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
    }
}
