//
//  SecurityLevels.swift
//  Legend
//
//  The Sysop's security level table (Renegade's *P system configuration): the bands of levels and their names, and
//  each menu command's ACS (lowest level, flags it needs, flags that keep you out).
//  REM: Rep Crew's Access Levels screen, brought over with his word, 2026-10-30.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

struct SecurityLevels: View {
    @EnvironmentObject private var session: Session
    @State private var table = AccessTable.starter
    @State private var loaded = false
    @State private var saving = false
    @State private var note: String?

    var body: some View {
        MenuFrame(page: "Security Levels") {
            if !session.isSysop {
                Section { Text("Only the head coach sets the security levels.").font(AppFont.body) }
            } else {
                Section {
                    ForEach($table.bands) { $band in
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Name", text: $band.name).font(AppFont.bodyBold)
                            HStack {
                                LevelField(title: "From", value: $band.low)
                                Text("to").font(AppFont.body)
                                LevelField(title: "To", value: $band.high)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .onDelete { table.bands.remove(atOffsets: $0) }
                    Button {
                        table.bands.append(AccessBand(low: 0, high: 0, name: "New band"))
                    } label: {
                        Label("Add Band", systemImage: "plus.circle.fill").font(AppFont.bodyBold)
                    }
                } header: {
                    Text("Levels 0–255").font(AppFont.body)
                } footer: {
                    Text("Earned on their own: 6 application in, 11 validated, 250 Coach, 255 Head Coach.").font(AppFont.body)
                }

                Section {
                    Text("Each command has one rule: level 11, flags like G or AA, joined with and, or, not and ( ). Example: level 11 and (G or AA) and not X. Empty lets everyone in.")
                        .font(AppFont.body)
                } header: {
                    Text("Command rules").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                }
                ForEach(Command.allCases.filter { !$0.isSysopOnly }) { command in
                    Section {
                        RuleField(rule: Binding(
                            get: { table.access(command).expression },
                            set: { value in setRule(command, value) }))
                    } header: {
                        Text(command.label).font(AppFont.body)
                    }
                }
                Section {
                    ForEach(Command.allCases.filter(\.isSysopOnly)) { command in
                        Text(command.label).font(AppFont.body)
                    }
                } header: {
                    Text("Head coach only").font(AppFont.body)
                } footer: {
                    Text("These save to the system only when the head coach makes the change, so no rule can open them to anyone else.")
                        .font(AppFont.body)
                }

                Section {
                    Button { Task { await save() } } label: {
                        HStack {
                            Text("Save Security Levels").font(AppFont.bodyBold)
                            Spacer()
                            if saving { ProgressView() }
                        }
                    }
                    .disabled(saving || table == session.table || hasBadRule)
                } footer: {
                    Text(hasBadRule ? "Fix the rule marked in red first." : note ?? "The head coach always has every command.").font(AppFont.body)
                }
            }
        }
        .toolbar { if session.isSysop { EditButtonOnPhone().font(AppFont.body) } }
        .onAppear {
            if !loaded { table = session.table; loaded = true }
        }
    }

    private func setRule(_ command: Command, _ text: String) {
        guard text != table.access(command).expression else { return }
        var commands = table.commands ?? [:]
        commands[command.rawValue] = CommandAccess(rule: text)
        table.commands = commands
    }

    private var hasBadRule: Bool {
        Command.allCases.contains { AccessRule.problem(table.access($0).expression) != nil }
    }

    private func save() async {
        guard var info = session.system else { return }
        saving = true
        note = nil
        info.table = table
        do {
            try await Board.saveSystemInfo(info)
            session.systemChanged(info)
            note = "Saved for the whole system."
        } catch {
            note = Board.explain(error)
        }
        saving = false
    }
}

/// A level 0–255, typed.
private struct LevelField: View {
    let title: String
    @Binding var value: Int
    @State private var text = ""

    var body: some View {
        TextField(title, text: $text)
            .font(AppFont.body)
            .phoneKeyboard(.numberPad)
            .frame(maxWidth: 90)
            .onAppear { text = String(value) }
            .onChange(of: text) { _, new in
                if let number = Int(new) { value = min(255, max(0, number)) }
            }
    }
}

/// One rule, typed, read as you go: a problem shows in red under it.
/// REM: shared by commands (Security Levels) and content (Logon Sequence, announcements).
struct RuleField: View {
    var title = "Rule (empty = everyone)"
    @Binding var rule: String
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // REM: his feedback, build 56 (2026-11-02): he typed the Sysop's Screen text into this box because its label
            // was a placeholder cut off at "Who sees this step (emp…". The label now sits above the box and always wraps.
            Text(title).font(AppFont.finePrint).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField("Rule, like level 11 and not X", text: $text, axis: .vertical)
                .font(AppFont.body)
                .monospaced()
                .capitalizeOnPhone(.never)
                .autocorrectionDisabled()
                .onAppear { text = rule }
                .onChange(of: text) { _, new in rule = new }
            if let problem = AccessRule.problem(text) {
                Text(problem).font(AppFont.body).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
