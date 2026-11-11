//
//  LogonSequenceEditor.swift
//  Legend
//
//  Sysop Menu → Logon Sequence: the steps every user sees each time Legend starts fresh, in the Sysop's order,
//  each switched on or off; the announcements; and the Sysop's own screen.
//  REM: his words, 2026-11-01: "a panel of toggle switches set by the sysop" · "they should also have grabbers to
//  rearrange the sequence order".
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

struct LogonSequenceEditor: View {
    @EnvironmentObject private var session: Session
    @State private var settings = LogonSettings()
    @State private var newAnnouncement = ""
    /// amber 273: Must Read and how long it lasts.
    @State private var newMustRead = false
    @State private var newLength = MustReadLength.never
    @State private var newRule = ""
    @State private var working = false
    @State private var note: String?
    @State private var problem: String?
    @State private var surveys: [SavedSurvey] = []

    var body: some View {
        MenuFrame(page: "Logon Sequence") {
            if !session.isSysop {
                Section { Text("Only the head coach sets the logon sequence.").font(AppFont.body) }
            } else {
                Section {
                    ForEach($settings.steps) { $setting in
                        stepRow($setting)
                    }
                    .onMove { settings.steps.move(fromOffsets: $0, toOffset: $1) }
                } header: {
                    Text("Steps, in order").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                } footer: {
                    Text("Runs each time a crew member starts Rep Crew Accountability fresh (after swiping it closed), not when it comes back from the background. Drag a step by its grabber to change the order. A step with nothing new is passed over.")
                        .font(AppFont.body)
                }
                Section {
                    TextField("Write an announcement", text: $newAnnouncement, axis: .vertical)
                        .font(AppFont.body)
                        .lineLimit(2...6)
                    RuleField(title: "Who sees it (empty = everyone)", rule: $newRule)
                    Toggle(isOn: $newMustRead) { Text("Must Read").font(AppFont.bodyBold) }
                        .accessibilityIdentifier("mustReadSwitch")
                    if newMustRead {
                        Picker("Expires", selection: $newLength) {
                            ForEach(MustReadLength.allCases) { Text($0.label).tag($0) }
                        }
                        .font(AppFont.body)
                    }
                    Button("Post Announcement") {
                        let text = newAnnouncement.trimmingCharacters(in: .whitespacesAndNewlines)
                        let rule = newRule.trimmingCharacters(in: .whitespaces)
                        settings.announcements.insert(Announcement(text: text, rule: rule.isEmpty ? nil : rule, mustRead: newMustRead,
                                                                   expires: newMustRead ? newLength.expires : nil), at: 0)
                        newAnnouncement = ""
                        newRule = ""
                        newMustRead = false
                        newLength = .never
                    }
                    .font(AppFont.bodyBold)
                    .disabled(newAnnouncement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || AccessRule.problem(newRule) != nil)
                    ForEach(settings.announcements) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.posted.formatted(date: .abbreviated, time: .shortened)).font(AppFont.body).foregroundStyle(.secondary)
                            Text(item.text).font(AppFont.body)
                            if item.mustRead {
                                Text(item.isExpired ? "Must Read · Expired" : item.expires.map { "Must Read · until \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "Must Read")
                                    .font(AppFont.bodyBold)
                            }
                            if let rule = item.rule, !rule.isEmpty {
                                Text("Who sees it: \(rule)").font(AppFont.body).monospaced().foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { settings.announcements.remove(atOffsets: $0) }
                } header: {
                    Text("Announcements").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                } footer: {
                    Text("Each crew member sees the ones posted since their last visit. A Must Read one covers the screen on each crew member's next open until they scroll to the end and accept it; new crew members get every one still running.").font(AppFont.body)
                }
                Section {
                    TextField("Title", text: $settings.screenTitle).font(AppFont.body)
                    TextField("What every crew member reads", text: $settings.screenText, axis: .vertical)
                        .font(AppFont.body)
                        .lineLimit(3...10)
                    RuleField(title: "Who sees it (empty = everyone)", rule: Binding(
                        get: { settings.screenRule ?? "" },
                        set: { settings.screenRule = $0.isEmpty ? nil : $0 }))
                } header: {
                    Text("Welcome Message").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                } footer: {
                    Text("Shown every day while its step is on. Left blank, it's passed over.").font(AppFont.body)
                }
                // REM: his feedback, build 56 (2026-11-02): "Does save button work it should save each character typed
                // automatically". Everything saves on its own a moment after you stop typing; this line says where it stands.
                Section {
                    AutosaveStatus(working: working, dirty: settings != (session.system?.logon ?? LogonSettings()), ready: settings.rulesRead,
                                   notReady: "Not saved: fix the rule marked in red.")
                } footer: {
                    if let problem {
                        Text(problem).font(AppFont.body).foregroundStyle(.red)
                    } else if let note {
                        Text(note).font(AppFont.body)
                    }
                }
            }
        }
        #if os(iOS)
        // REM: the grabbers show only in edit mode, so the panel is always in it.
        .environment(\.editMode, .constant(.active))
        #endif
        .onAppear { settings = session.system?.logon ?? LogonSettings(); settings.steps = settings.ordered }
        .autosave($settings, dirty: session.isSysop && settings != (session.system?.logon ?? LogonSettings()), ready: settings.rulesRead) {
            await save()
        }
        .task {
            guard let key = session.myKey, let sysop = session.system?.sysop,
                  let library = try? await Board.surveyLibrary(sysop: sysop, myKey: key) else { return }
            surveys = library.surveys
        }
    }

    @ViewBuilder
    private func stepRow(_ setting: Binding<LogonStepSetting>) -> some View {
        let step = setting.wrappedValue.step
        if Client.hides(step) {
            EmptyView()
        } else if step.isBuilt {
            VStack(alignment: .leading, spacing: 6) {
                Toggle(isOn: setting.on) { label(step) }
                if setting.wrappedValue.on, step == .survey || step == .announcements {
                    Picker(selection: Binding(get: { setting.wrappedValue.pick ?? "" },
                                              set: { setting.wrappedValue.pick = $0.isEmpty ? nil : $0 })) {
                        if step == .survey {
                            Text("The survey set to All crew members").tag("")
                            ForEach(surveys) { s in Text(s.title).tag(s.id.uuidString) }
                        } else {
                            Text("Every new announcement").tag("")
                            ForEach(settings.announcements) { a in Text(String(a.text.prefix(40))).tag(a.id.uuidString) }
                        }
                    } label: {
                        Text(step == .survey ? "Survey" : "Announcement").font(AppFont.body)
                    }
                    .font(AppFont.body)
                    if step == .announcements, setting.wrappedValue.pick != nil {
                        Text("A picked announcement shows at every logon until you change it.")
                            .font(AppFont.finePrint).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if setting.wrappedValue.on {
                    RuleField(title: "Who sees this step (empty = everyone)", rule: Binding(
                        get: { setting.wrappedValue.rule ?? "" },
                        set: { setting.wrappedValue.rule = $0.isEmpty ? nil : $0 }))
                }
            }
        } else {
            label(step).opacity(0.45).accessibilityLabel("\(step.title), not built yet")
        }
    }

    private func label(_ step: LogonStep) -> some View {
        HStack(spacing: 14) {
            Image(systemName: step.icon).font(AppFont.heading).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(step.title).font(AppFont.bodyBold).foregroundStyle(.primary)
                Text(step.detail).font(AppFont.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
    }

    private func save() async {
        working = true
        problem = nil
        note = nil
        do {
            try await Board.saveLogon(settings)
            if var info = session.system {
                info.logon = settings
                session.systemChanged(info)
            }
            note = "Saved. Crew members see it the next time they start Rep Crew Accountability fresh."
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }
}
