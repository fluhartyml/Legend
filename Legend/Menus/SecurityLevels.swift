//
//  SecurityLevels.swift
//  Legend
//
//  The Sysop's security level table (Renegade's *P system configuration): the bands of levels and their names, and
//  each menu command's ACS (lowest level, flags it needs, flags that keep you out).
//  REM: Rep Crew's Access Levels screen, brought over with his word, 2026-10-30.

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
                Section { Text("Only the Sysop sets the security levels.").font(AppFont.body) }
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
                    Text("Earned on their own: 6 application in, 11 validated, 250 Co-Sysop, 255 Sysop.").font(AppFont.body)
                }

                ForEach(Command.allCases) { command in
                    Section {
                        LevelField(title: "Lowest level", value: Binding(
                            get: { table.access(command).minLevel },
                            set: { value in edit(command) { $0.minLevel = value } }))
                        FlagField(title: "Needs flags", flags: Binding(
                            get: { table.access(command).requires },
                            set: { value in edit(command) { $0.requires = value } }))
                        FlagField(title: "Blocked by flags", flags: Binding(
                            get: { table.access(command).blockedBy },
                            set: { value in edit(command) { $0.blockedBy = value } }))
                    } header: {
                        Text(command.label).font(AppFont.body)
                    }
                }

                Section {
                    Button { Task { await save() } } label: {
                        HStack {
                            Text("Save Security Levels").font(AppFont.bodyBold)
                            Spacer()
                            if saving { ProgressView() }
                        }
                    }
                    .disabled(saving || table == session.table)
                } footer: {
                    Text(note ?? "The Sysop always has every command.").font(AppFont.body)
                }
            }
        }
        .toolbar { if session.isSysop { EditButton().font(AppFont.body) } }
        .onAppear {
            if !loaded { table = session.table; loaded = true }
        }
    }

    private func edit(_ command: Command, _ change: (inout CommandAccess) -> Void) {
        var rule = table.access(command)
        change(&rule)
        var commands = table.commands ?? [:]
        commands[command.rawValue] = rule
        table.commands = commands
    }

    private func save() async {
        guard var info = session.system else { return }
        saving = true
        note = nil
        info.table = table
        do {
            try await Board.saveSystemInfo(info)
            session.systemChanged(info)
            note = "Saved for the whole board."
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
            .keyboardType(.numberPad)
            .frame(maxWidth: 90)
            .onAppear { text = String(value) }
            .onChange(of: text) { _, new in
                if let number = Int(new) { value = min(255, max(0, number)) }
            }
    }
}

/// Flags, typed as letters ("G AA").
private struct FlagField: View {
    let title: String
    @Binding var flags: [String]
    @State private var text = ""

    var body: some View {
        TextField(title, text: $text)
            .font(AppFont.body)
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .onAppear { text = flags.joined(separator: " ") }
            .onChange(of: text) { _, new in flags = SurveyFlag.parse(new) }
    }
}
