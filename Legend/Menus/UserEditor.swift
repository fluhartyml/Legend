//
//  UserEditor.swift
//  Legend
//
//  Renegade's *U: every caller, their level, flags, title and bans. The Sysop sets levels, flags and titles and makes
//  Co-Sysops; a Co-Sysop can ban, and lift their own bans. The Sysop lifts anyone's ban with a pardon.
//  REM: his word, 2026-10-30: "yes build bans and co-sysops next can you use the acs levels we had in the rep crew app?"
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

/// One caller as the User Editor sees them.
struct CallerRow: Identifiable, Equatable {
    var caller: Caller
    var access: CallerAccess
    var bans: [Ban]
    var validated: Bool
    /// Checklist #52: joined someone's challenge (16), started their own (55). EarnedSteps.swift.
    var joined = false
    var led = false
    var id: String { caller.id }
}

struct UserEditor: View {
    @EnvironmentObject private var session: Session
    /// Show only the Co-Sysops (Sysop Menu → Co-Sysops).
    var coSysopsOnly = false
    @State private var rows: [CallerRow] = []
    @State private var loading = true
    @State private var problem: String?

    private var shown: [CallerRow] {
        coSysopsOnly ? rows.filter { session.system?.coSysops.contains($0.id) == true } : rows
    }

    var body: some View {
        MenuFrame(page: coSysopsOnly ? "Coaches" : "Crew Member Editor") {
            if !session.can(.userEditor) {
                Section { Text("Your security level doesn't open the Crew Member Editor.").font(AppFont.body) }
            } else if loading {
                Section { ProgressView() }
            } else {
                Section {
                    if shown.isEmpty {
                        Text(coSysopsOnly ? "No coaches yet. Make one from the Crew Member Editor." : "No crew members yet.")
                            .font(AppFont.body).foregroundStyle(.secondary)
                    }
                    ForEach(shown) { row in
                        NavigationLink {
                            CallerEditor(row: row) { updated in
                                if let index = rows.firstIndex(where: { $0.id == updated.id }) { rows[index] = updated }
                            }
                        } label: {
                            HStack(spacing: 12) {
                            CallerAvatar(key: row.id)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.caller.handle).font(AppFont.bodyBold)
                                Text("\(level(row)) · \(session.table.name(for: level(row)))")
                                    .font(AppFont.body).foregroundStyle(.secondary)
                                if !row.bans.isEmpty {
                                    Label("Banned", systemImage: "nosign").font(AppFont.bodyBold).foregroundStyle(.red)
                                }
                            }
                            }
                        }
                        // REM: amber 263: long-press → Set Access Level (SetAccessLevel.swift).
                        .setAccessLevelMenu(key: row.id, handle: row.caller.handle) { access in
                            if let index = rows.firstIndex(where: { $0.id == row.id }) { rows[index].access = access }
                        }
                    }
                }
            }
            if let problem {
                Section { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            }
        }
        .refreshable { await load() }
        .task { if loading { await load() }; await session.loadSealedNames() }
    }

    private func level(_ row: CallerRow) -> Int {
        UserEditor.level(of: row, system: session.system)
    }

    /// The higher of what they earned and what the Sysop set.
    static func level(of row: CallerRow, system: SystemInfo?) -> Int {
        let earned = Earned.level(applied: true, zipVerified: row.caller.zipVerified, sysopValidated: row.validated,
                                  coSysop: system?.coSysops.contains(row.id) == true, sysop: system?.sysop == row.id,
                                  joined: row.joined, led: row.led)
        return max(earned, row.access.level)
    }

    private func load() async {
        guard let me = session.myKey, let system = session.system else { loading = false; return }
        problem = nil
        do {
            rows = try await UserEditor.rows(for: try await Board.allCallers(), system: system, myKey: me)
        } catch {
            problem = Board.explain(error)
        }
        loading = false
    }

    /// Each caller with their access, bans and validation, as the User Editor shows them.
    static func rows(for callers: [Caller], system: SystemInfo, myKey me: String) async throws -> [CallerRow] {
        let keys = callers.map(\.id)
        let access = try await Board.access(keys, sysop: system.sysop, myKey: me)
        let bans = try await Board.bans(on: keys, info: system, access: access, myKey: me)
        let validated = try await Board.validated(keys, sysop: system.sysop, myKey: me)
        let steps = await EarnedSteps.load(keys, myKey: me)   // checklist #52
        return callers.map { CallerRow(caller: $0, access: access[$0.id] ?? CallerAccess(),
                                       bans: bans[$0.id] ?? [], validated: validated.contains($0.id),
                                       joined: steps.joined.contains($0.id), led: steps.led.contains($0.id)) }
    }
}

/// Opens one caller in the User Editor by key (from a report).
struct CallerEditorLoader: View {
    @EnvironmentObject private var session: Session
    let key: String
    @State private var row: CallerRow?
    @State private var problem: String?

    var body: some View {
        if let row {
            CallerEditor(row: row) { _ in }
        } else {
            MenuFrame(page: "Crew Member Editor") {
                Section {
                    if let problem {
                        Text(problem).font(AppFont.body).foregroundStyle(.red)
                    } else {
                        ProgressView()
                    }
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        guard let me = session.myKey, let system = session.system else { return }
        do {
            guard let caller = try await Board.caller(key) else {
                problem = "That crew member isn't on \(Client.place) anymore."
                return
            }
            row = try await UserEditor.rows(for: [caller], system: system, myKey: me).first
        } catch {
            problem = Board.explain(error)
        }
    }
}

/// One caller: who they are, their survey answers, their level, flags and title, Co-Sysop, and bans.
struct CallerEditor: View {
    @EnvironmentObject private var session: Session
    @State var row: CallerRow
    let changed: (CallerRow) -> Void

    @State private var levelText = ""
    @State private var flagText = ""
    @State private var title = ""
    @State private var banReason = ""
    @State private var banOpen = false
    @State private var confirmingBan = false
    @State private var working = false
    @State private var problem: String?
    @State private var note: String?

    private var me: String { session.myKey ?? "" }
    private var isSysopRow: Bool { session.system?.sysop == row.id }
    private var isCoSysopRow: Bool { session.system?.coSysops.contains(row.id) == true }
    /// A Co-Sysop can't ban the Sysop or another Co-Sysop; the Sysop can ban anyone but themself.
    private var canBan: Bool {
        guard row.id != me, !isSysopRow else { return false }
        return session.isSysop || (session.isCoSysop && !isCoSysopRow)
    }
    private var myBan: Ban? { row.bans.first { $0.by == me } }

    var body: some View {
        MenuFrame(page: row.caller.handle) {
            // REM: his feedback, build 56 (2026-11-02): "Users should have an avatar or profile picture" · "and a banner".
            Section {
                CallerHeader(key: row.id)
                    .listRowInsets(EdgeInsets())
                    .padding(.bottom, 8)
            }
            Section {
                Text(session.realName(of: row.caller)).font(AppFont.body)
                let level = UserEditor.level(of: row, system: session.system)
                Text("Level \(level) · \(session.table.name(for: level))").font(AppFont.bodyBold)
                let flags = SurveyFlag.combined(row.caller.flags, session.isSysop ? setFlags : row.access.flags)
                if session.isSysop {
                    // REM: GV-120, his answer 18:2x: "will that "TOO" flag be editable inplace?" → yes: the Flags line itself
                    // REM: is the editor — each flag a tag with its own remove button, survey flags too, and Add Flag at the end.
                    FlagTags(flags: flags, survey: Set(row.caller.flags), remove: removeFlag, add: addFlag)
                } else if !flags.isEmpty {
                    Text("Flags \(flags.joined(separator: " "))").font(AppFont.body).monospaced()
                }
                if !row.access.title.isEmpty { Text(row.access.title).font(AppFont.body) }
            }

            if session.isSysop {
                Section {
                    TextField("Level 0–255", text: $levelText).font(AppFont.body).phoneKeyboard(.numberPad)
                    LevelSnapArrows(levelText: $levelText)   // amber 263
                    TextField("Title", text: $title).font(AppFont.body)
                    // REM: autosaves like every editor (his "yes make them all autosave shake to undo", 2026-11-02).
                    AutosaveStatus(working: working, dirty: accessEdited, ready: levelReads, notReady: "Not saved: the level must be 0 to 255.")
                } header: {
                    Text("Set by the head coach").font(AppFont.body)
                } footer: {
                    Text("Their level is the higher of this and what they've earned. Flags are edited on the Flags line above.")
                        .font(AppFont.body)
                }
                if !isSysopRow {
                    Section {
                        Toggle(isOn: Binding(get: { isCoSysopRow }, set: { on in Task { await setCoSysop(on) } })) {
                            Text("Coach").font(AppFont.bodyBold)
                        }
                        .disabled(working)
                    } footer: {
                        Text("Coaches open Coach Mode and the Crew Member Editor, and can ban crew members.").font(AppFont.body)
                    }
                }
            }

            if !row.bans.isEmpty {
                Section {
                    ForEach(row.bans) { ban in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Banned by \(ban.by == session.system?.sysop ? "the head coach" : ban.by == me ? "you" : "a coach")")
                                .font(AppFont.bodyBold)
                            if !ban.reason.isEmpty { Text(ban.reason).font(AppFont.body) }
                        }
                    }
                    if myBan != nil {
                        Button("Lift My Ban") { Task { await liftMyBan() } }.font(AppFont.bodyBold).disabled(working)
                    }
                    if session.isSysop {
                        // REM: only a ban's maker can delete it in CloudKit, so the Sysop lifts everyone's with a pardon
                        // stamped on the caller's access: every ban older than it stops counting.
                        Button("Pardon: Lift Every Ban") { Task { await pardon() } }.font(AppFont.bodyBold).disabled(working)
                    }
                } header: {
                    Text("Bans").font(AppFont.body)
                }
            }

            // REM: GV-122, his word (Legend 177 TestFlight): "Man should be behind a reveal and needs an intentional save
            // button" (read as "Ban"). GV-122.1: "Too easy to accidentally ban someone". Ban folds away behind a closed
            // reveal, and banning takes a deliberate Ban press and a confirm; it never autosaves like the rest of the editor.
            if canBan && myBan == nil {
                Section {
                    #if os(tvOS)
                    // REM: tvOS has no DisclosureGroup, so a button opens and closes the reveal there.
                    Button { banOpen.toggle() } label: {
                        HStack {
                            Text("Ban").font(AppFont.bodyBold)
                            Spacer()
                            Image(systemName: banOpen ? "chevron.down" : "chevron.right")
                        }
                    }
                    if banOpen { banControls }
                    #else
                    DisclosureGroup(isExpanded: $banOpen) {
                        banControls
                    } label: {
                        Text("Ban").font(AppFont.bodyBold)
                    }
                    #endif
                }
                .confirmationDialog("Ban \(row.caller.handle)?", isPresented: $confirmingBan, titleVisibility: .visible) {
                    Button("Ban", role: .destructive) { Task { await ban() } }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("You can lift it later from this editor.")
                }
            }

            if !row.caller.answers.isEmpty {
                Section {
                    ForEach(row.caller.answers, id: \.self) { answer in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(answer.question).font(AppFont.body).foregroundStyle(.secondary)
                            Text(answer.answer).font(AppFont.bodyBold)
                        }
                    }
                } header: {
                    Text("Survey answers").font(AppFont.body)
                }
            }

            if let note {
                Section { Text(note).font(AppFont.body).foregroundStyle(.secondary) }
            }
            if let problem {
                Section { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            }
        }
        .autosave(Binding(get: { [levelText, flagText, title] }, set: { levelText = $0[0]; flagText = $0[1]; title = $0[2] }),
                  dirty: session.isSysop && accessEdited, ready: levelReads) { await saveAccess() }
        .onAppear {
            levelText = row.access.level == 0 ? "" : String(row.access.level)
            flagText = SurveyFlag.normalized(row.access.flags).joined(separator: " ")
            title = row.access.title
        }
    }

    /// The ban's reason and its Ban button, inside the closed reveal. Pressing Ban only asks; the confirm bans.
    @ViewBuilder private var banControls: some View {
        TextField("Reason (the crew member sees it)", text: $banReason, axis: .vertical).font(AppFont.body)
        Button(role: .destructive) { confirmingBan = true } label: {
            Text("Ban \(row.caller.handle)").font(AppFont.bodyBold)
        }
        .disabled(working)
    }

    private func run(_ work: () async throws -> Void, done: String) async {
        working = true
        problem = nil
        note = nil
        do {
            try await work()
            note = done
            changed(row)
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }

    /// The head coach's flags being edited, "-FLAG" marks included (GV-120). Kept as text so autosave and undo carry it.
    private var setFlags: [String] { SurveyFlag.normalized(flagText.split(separator: " ").map(String.init)) }

    private func removeFlag(_ flag: String) {
        var tokens = setFlags.filter { $0 != flag }
        if row.caller.flags.contains(flag) { tokens.append("-" + flag) }
        flagText = SurveyFlag.normalized(tokens).joined(separator: " ")
    }

    private func addFlag(_ flag: String) {
        var tokens = setFlags.filter { $0 != "-" + flag }
        if !row.caller.flags.contains(flag) { tokens.append(flag) }
        flagText = SurveyFlag.normalized(tokens).joined(separator: " ")
    }

    private var levelReads: Bool { Int(levelText).map { (0...255).contains($0) } ?? levelText.isEmpty }
    private var accessEdited: Bool {
        (Int(levelText) ?? 0) != row.access.level || setFlags != SurveyFlag.normalized(row.access.flags)
            || title.trimmingCharacters(in: .whitespaces) != row.access.title
    }

    private func saveAccess() async {
        var access = row.access
        access.level = Int(levelText) ?? 0
        access.flags = setFlags
        access.title = title.trimmingCharacters(in: .whitespaces)
        await run({
            try await Board.saveAccess(access, for: row.id)
            row.access = access
        }, done: "Saved.")
    }

    private func setCoSysop(_ on: Bool) async {
        guard var info = session.system else { return }
        if on {
            if !info.coSysops.contains(row.id) { info.coSysops.append(row.id) }
        } else {
            info.coSysops.removeAll { $0 == row.id }
        }
        await run({
            try await Board.saveSystemInfo(info)
            session.systemChanged(info)
        // REM: GV-123, his word: "A coach not a co sysop" ("OG iPOD is a Co-Sysop." → "… is a Coach.").
        }, done: on ? "\(row.caller.handle) is a Coach." : "\(row.caller.handle) is no longer a Coach.")
    }

    private func ban() async {
        let reason = banReason.trimmingCharacters(in: .whitespacesAndNewlines)
        await run({
            try await Board.ban(row.id, reason: reason, myKey: me)
            session.log("%UN banned \(row.caller.handle)")
            row.bans.append(Ban(caller: row.id, by: me, reason: reason, made: Date()))
            banReason = ""
        }, done: "\(row.caller.handle) is banned.")
    }

    private func liftMyBan() async {
        await run({
            try await Board.liftBan(row.id, myKey: me)
            row.bans.removeAll { $0.by == me }
        // REM: GV-122.1, his word 18:2x: "if it cant say {@crewmember} ban is lifted "ban is lifted" is sufficient".
        }, done: row.caller.handle.isEmpty ? "Ban is lifted." : "\(row.caller.handle)'s ban is lifted.")
    }

    private func pardon() async {
        var access = row.access
        access.pardoned = Date()
        await run({
            // REM: lift the Sysop's own ban outright too, so a later re-ban isn't hidden by an old record.
            try await Board.liftBan(row.id, myKey: me)
            try await Board.saveAccess(access, for: row.id)
            row.access = access
            row.bans = []
        }, done: "Every ban on \(row.caller.handle) is lifted.")
    }
}

/// GV-120: the Flags line, editable in place for the head coach — each flag a tag with its own remove button (survey
/// flags marked), then Add Flag.
private struct FlagTags: View {
    let flags: [String]
    let survey: Set<String>
    let remove: (String) -> Void
    let add: (String) -> Void
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(flags.isEmpty ? "Flags: none" : "Flags").font(AppFont.bodyBold)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), alignment: .leading)], alignment: .leading, spacing: 8) {
                ForEach(flags, id: \.self) { flag in
                    Button { remove(flag) } label: {
                        Label(survey.contains(flag) ? "\(flag) · survey" : flag, systemImage: "xmark.circle.fill")
                            .font(AppFont.body).monospaced()
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Remove flag \(flag)")
                }
            }
            #if !os(tvOS)
            HStack {
                TextField("Add Flag, like G or AA", text: $draft)
                    .font(AppFont.body)
                    .capitalizeOnPhone(.characters)
                    .autocorrectionDisabled()
                    .onSubmit(addDraft)
                Button("Add", action: addDraft)
                    .font(AppFont.bodyBold)
                    .disabled(SurveyFlag.parse(draft).isEmpty)
            }
            #endif
        }
        .padding(.vertical, 4)
    }

    private func addDraft() {
        for flag in SurveyFlag.parse(draft) { add(flag) }
        draft = ""
    }
}
