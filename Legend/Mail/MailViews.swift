//
//  MailViews.swift
//  Legend
//
//  The mail engine's screens, after Apple Mail: Mailboxes (Inbox, Archive, Trash, the account's smart mailboxes, then
//  the user's own, nested) → a mailbox's letters (unread dot, sender, tag, preview, date; Mail's swipes) → the reader
//  (From, date, the whole letter; Reply, Archive, Move, Delete, Mark as Unread, Previous / Next).
//  REM: his words, 2026-11-03: "folders or sub folders like apple mail uses mailboxes apple mail should be the
//  inspiration of the mail subsystem". His 2026-10-30 mail reader rule and 2026-11-02 "its the workflow / muscle memory"
//  (Mail's swipes) carry over from the old Sysop Mail screen.

import SwiftUI

/// The account's mailboxes. Put it inside a MenuFrame.
struct MailboxesSections: View {
    let account: MailAccount
    @ObservedObject private var store = MailboxStore.shared
    @State private var mail: [MailMessage] = []
    @State private var loading = true
    @State private var problem: String?
    @State private var naming: NewFolderRequest?
    @State private var renaming: MailFolder?

    var body: some View {
        Section {
            box("Inbox", "tray.fill", .inbox)
            box("Archive", "archivebox.fill", .archive)
            box("Trash", "trash.fill", .trash)
            ForEach(account.smart) { smart in box(smart.name, smart.icon, .smart(smart.id)) }
        } header: {
            Text(account.name).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            if loading { ProgressView() } else if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
        }
        Section {
            ForEach(store.tree(account.key), id: \.folder.id) { item in
                box(item.folder.name, "folder.fill", .folder(item.folder.id))
                    .padding(.leading, CGFloat(item.depth) * 24)
                    .contextMenu {
                        Button("New Mailbox Inside") { naming = NewFolderRequest(parent: item.folder.id) }
                        Button("Rename") { renaming = item.folder }
                        Button("Delete Mailbox", role: .destructive) { store.deleteFolder(account.key, item.folder.id) }
                    }
            }
            Button { naming = NewFolderRequest(parent: nil) } label: {
                Label("New Mailbox", systemImage: "folder.badge.plus").font(AppFont.bodyBold)
            }
        } header: {
            Text("My Mailboxes").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            Text("Touch and hold a mailbox (or right-click it on a Mac) to add one inside it, rename it, or delete it. Deleting a mailbox moves its letters to the mailbox it was in.")
                .font(AppFont.body)
        }
        .sheet(item: $naming) { request in
            MailboxNameSheet(title: "New Mailbox", start: "", account: account, parent: request.parent, choosesParent: true) { name, parent in
                store.newFolder(account.key, named: name, in: parent)
            }
        }
        .sheet(item: $renaming) { folder in
            MailboxNameSheet(title: "Rename Mailbox", start: folder.name, account: account, parent: folder.parent, choosesParent: false) { name, _ in
                store.rename(account.key, folder.id, to: name)
            }
        }
        .task { if loading { await load() } }
    }

    private func letters(in place: MailPlace) -> [MailMessage] {
        switch place {
        case .smart(let id):
            guard let smart = account.smart.first(where: { $0.id == id }) else { return [] }
            // REM: GV-119, his word (Legend 177 TestFlight): "I archived these messages in the messages inbox" — a smart mailbox
            // REM: (Suggestions) shows only letters still in the Inbox; archived, filed or trashed ones leave it.
            return mail.filter { smart.matches($0) && store.place(account.key, $0.id) == .inbox }
        default:
            return mail.filter { store.place(account.key, $0.id) == place }
        }
    }

    private func box(_ name: String, _ icon: String, _ place: MailPlace) -> some View {
        let here = letters(in: place)
        let unread = here.filter { !store.isRead(account.key, $0.id) }.count
        return NavigationLink {
            MailboxScreen(account: account, name: name, place: place, all: mail) { await load() }
        } label: {
            HStack {
                Label(name, systemImage: icon).font(AppFont.body)
                Spacer()
                if unread > 0 && place != .trash {
                    Text("\(unread)").font(AppFont.bodyBold).foregroundStyle(.secondary).monospacedDigit()
                }
            }
        }
        .accessibilityLabel(unread > 0 && place != .trash ? "\(name), \(unread) unread" : name)
    }

    private func load() async {
        problem = nil
        do { mail = try await account.load() } catch { problem = Board.explain(error) }
        loading = false
    }
}

private struct NewFolderRequest: Identifiable {
    let id = UUID()
    let parent: String?
}

/// Name a mailbox, and (for a new one) choose the mailbox it goes inside.
private struct MailboxNameSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = MailboxStore.shared
    let title: String
    let start: String
    let account: MailAccount
    @State var parent: String?
    let choosesParent: Bool
    let done: (String, String?) -> Void
    @State private var name = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Mailbox name", text: $name).font(AppFont.body)
                }
                if choosesParent {
                    Section {
                        Picker("Inside", selection: $parent) {
                            Text("My Mailboxes (top level)").tag(String?.none)
                            ForEach(store.tree(account.key), id: \.folder.id) { item in
                                Text(String(repeating: "    ", count: item.depth) + item.folder.name).tag(Optional(item.folder.id))
                            }
                        }
                        .font(AppFont.body)
                    }
                }
            }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        done(name.trimmingCharacters(in: .whitespaces), parent)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { name = start }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 280)
        #endif
    }
}

/// One mailbox's letters, newest first.
struct MailboxScreen: View {
    let account: MailAccount
    let name: String
    let place: MailPlace
    let all: [MailMessage]
    let reload: () async -> Void
    @ObservedObject private var store = MailboxStore.shared
    @State private var moving: MailMessage?

    private var shown: [MailMessage] {
        let here: [MailMessage]
        if case .smart(let id) = place, let smart = account.smart.first(where: { $0.id == id }) {
            here = all.filter { smart.matches($0) && store.place(account.key, $0.id) == .inbox }  // GV-119
        } else {
            here = all.filter { store.place(account.key, $0.id) == place }
        }
        return here.sorted { ($0.sent ?? .distantPast) > ($1.sent ?? .distantPast) }
    }

    var body: some View {
        MenuFrame(page: name) {
            Section {
                if shown.isEmpty {
                    Text(place == .trash ? "Trash is empty." : "No letters.").font(AppFont.body).foregroundStyle(.secondary)
                }
                ForEach(shown) { letter in
                    NavigationLink {
                        MailReader(account: account, letters: shown, id: letter.id)
                    } label: {
                        MailRow(letter: letter, unread: !store.isRead(account.key, letter.id))
                    }
                    #if !os(tvOS)
                    .swipeActions(edge: .trailing) {
                        if place == .trash {
                            Button { store.move(account.key, letter.id, to: .inbox) } label: { Label("Inbox", systemImage: "tray.and.arrow.up") }.tint(.blue)
                        } else {
                            Button(role: .destructive) { store.move(account.key, letter.id, to: .trash) } label: { Label("Trash", systemImage: "trash") }
                            Button { moving = letter } label: { Label("Move", systemImage: "folder") }.tint(.indigo)
                        }
                    }
                    .swipeActions(edge: .leading) {
                        let isRead = store.isRead(account.key, letter.id)
                        Button { store.setRead(account.key, letter.id, !isRead) } label: {
                            Label(isRead ? "Unread" : "Read", systemImage: isRead ? "envelope.badge" : "envelope.open")
                        }
                        .tint(.blue)
                        if place != .archive {
                            Button { store.move(account.key, letter.id, to: .archive) } label: { Label("Archive", systemImage: "archivebox") }.tint(.purple)
                        }
                    }
                    #endif
                    .contextMenu {
                        Button("Move to…") { moving = letter }
                        if place != .archive { Button("Archive") { store.move(account.key, letter.id, to: .archive) } }
                        if place == .trash {
                            Button("Move to Inbox") { store.move(account.key, letter.id, to: .inbox) }
                        } else {
                            Button("Delete", role: .destructive) { store.move(account.key, letter.id, to: .trash) }
                        }
                    }
                }
            } footer: {
                let unread = shown.filter { !store.isRead(account.key, $0.id) }.count
                Text(unread == 0 ? "All read." : "\(unread) unread.").font(AppFont.body)
            }
        }
        .refreshable { await reload() }
        .sheet(item: $moving) { letter in MoveLetterSheet(account: account, letter: letter) }
    }
}

/// A letter's row: unread dot, sender, date, tag, two lines of preview.
struct MailRow: View {
    let letter: MailMessage
    let unread: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(unread ? Color.blue : Color.clear).frame(width: 10, height: 10).padding(.top, 7)
                .accessibilityLabel(unread ? "Unread" : "")
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(letter.from.isEmpty ? "No name" : letter.from).font(unread ? AppFont.bodyBold : AppFont.body)
                    Spacer()
                    Text(letter.sent.map(MailRow.when) ?? "").font(AppFont.body).foregroundStyle(.secondary)
                }
                if !letter.tag.isEmpty { Text(letter.tag).font(AppFont.body).foregroundStyle(.secondary) }
                Text(letter.text).font(AppFont.body).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }

    /// Mail-style dates: time today, the weekday this week, else the date.
    static func when(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
        if let days = cal.dateComponents([.day], from: date, to: Date()).day, days < 7 { return date.formatted(.dateTime.weekday(.wide)) }
        return date.formatted(date: .numeric, time: .omitted)
    }
}

/// Move a letter to any mailbox.
struct MoveLetterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = MailboxStore.shared
    let account: MailAccount
    let letter: MailMessage
    @State private var naming = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    target("Inbox", "tray.fill", .inbox, depth: 0)
                    target("Archive", "archivebox.fill", .archive, depth: 0)
                    target("Trash", "trash.fill", .trash, depth: 0)
                }
                Section {
                    ForEach(store.tree(account.key), id: \.folder.id) { item in
                        target(item.folder.name, "folder.fill", .folder(item.folder.id), depth: item.depth)
                    }
                    // REM: GV-116, his word (Legend 177 TestFlight): "Plus add new mailbox". Make it, name it, and the letter
                    // REM: moves straight into it.
                    Button { naming = true } label: {
                        Label("New Mailbox", systemImage: "folder.badge.plus").font(AppFont.bodyBold)
                    }
                    .accessibilityIdentifier("moveNewMailbox")
                } header: {
                    Text("My Mailboxes").font(AppFont.bodyBold).textCase(nil)
                }
            }
            .sheet(isPresented: $naming) {
                MailboxNameSheet(title: "New Mailbox", start: "", account: account, parent: nil, choosesParent: true) { name, parent in
                    let folder = store.newFolder(account.key, named: name, in: parent)
                    store.move(account.key, letter.id, to: .folder(folder.id))
                    dismiss()
                }
            }
            .navigationTitle("Move to…")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 420)
        #endif
    }

    private func target(_ name: String, _ icon: String, _ place: MailPlace, depth: Int) -> some View {
        let here = store.place(account.key, letter.id) == place
        return Button {
            store.move(account.key, letter.id, to: place)
            dismiss()
        } label: {
            HStack {
                Label(name, systemImage: icon).font(AppFont.body)
                Spacer()
                if here { Image(systemName: "checkmark").accessibilityLabel("Here now") }
            }
            .padding(.leading, CGFloat(depth) * 24)
        }
        .disabled(here)
    }
}

/// One letter, opened.
struct MailReader: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = MailboxStore.shared
    let account: MailAccount
    let letters: [MailMessage]
    @State var id: String
    @State private var moving: MailMessage?
    /// GV-117: the letter open full screen, and the sender whose profile was asked for on purpose (touch and hold).
    @State private var fullScreen: MailMessage?
    @State private var profileKey: String?

    private var index: Int? { letters.firstIndex { $0.id == id } }

    var body: some View {
        if let index {
            let letter = letters[index]
            let place = store.place(account.key, letter.id)
            MenuFrame(page: letter.tag.isEmpty ? account.name : letter.tag) {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        // REM: amber 100 / 100.1 (Rep Crew 229): the letter opens in full, and the sender's name at the top
                        // REM: is a button to their profile — never the other way round (Rep Crew 168: "it takes me to his
                        // REM: account. I can't read the rest of the letter.").
                        // REM: GV-117, his word (Legend 177 TestFlight): "The reveal next to the message should open the message to
                        // REM: full sreen so you can reply if needed it should not open to the user unless you do something
                        // REM: intentionally like long press on the @username". The › opens the letter full screen with Reply;
                        // REM: touch and hold the name (right-click on a Mac) for View Profile. Supersedes amber 100.1's tap.
                        Button { fullScreen = letter } label: {
                            HStack {
                                Label(letter.from.isEmpty ? "No name" : letter.from, systemImage: "person.crop.circle")
                                    .font(AppFont.heading).foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityHint(letter.fromKey.isEmpty ? "Opens the letter full screen" : "Opens the letter full screen. Touch and hold for their profile.")
                        .contextMenu {
                            if !letter.fromKey.isEmpty {
                                Button { profileKey = letter.fromKey } label: { Label("View Profile", systemImage: "person.crop.circle") }
                            }
                        }
                        .accessibilityActions {
                            if !letter.fromKey.isEmpty { Button("View Profile") { profileKey = letter.fromKey } }
                        }
                        if !letter.replyTo.isEmpty { Text(letter.replyTo).font(AppFont.body).foregroundStyle(.secondary) }
                        Text(letter.sent?.formatted(date: .complete, time: .shortened) ?? "").font(AppFont.body).foregroundStyle(.secondary)
                    }
                    Text(letter.text).font(AppFont.body).fixedSize(horizontal: false, vertical: true)
                        #if !os(tvOS)
                        .textSelection(.enabled)
                        #endif
                }
                Section {
                    if let reply = account.reply, !letter.replyTo.isEmpty {
                        Button { reply(letter) } label: { Label("Reply", systemImage: "arrowshape.turn.up.left.fill").font(AppFont.bodyBold) }
                    }
                    if place != .archive {
                        Button { store.move(account.key, letter.id, to: .archive); step(+1, orClose: true) } label: {
                            Label("Archive", systemImage: "archivebox").font(AppFont.body)
                        }
                    }
                    Button { moving = letter } label: { Label("Move to…", systemImage: "folder").font(AppFont.body) }
                    Button { store.setRead(account.key, letter.id, false); dismiss() } label: {
                        Label("Mark as Unread", systemImage: "envelope.badge").font(AppFont.body)
                    }
                    if place == .trash {
                        Button { store.move(account.key, letter.id, to: .inbox) } label: {
                            Label("Move to Inbox", systemImage: "tray.and.arrow.up").font(AppFont.body)
                        }
                    } else {
                        Button(role: .destructive) { store.move(account.key, letter.id, to: .trash); step(+1, orClose: true) } label: {
                            Label("Delete", systemImage: "trash").font(AppFont.body)
                        }
                    }
                }
                Section {
                    HStack {
                        Button { step(-1) } label: { Label("Previous", systemImage: "chevron.up") }.disabled(index == 0)
                        Spacer()
                        Text("\(index + 1) of \(letters.count)").font(AppFont.body).foregroundStyle(.secondary)
                        Spacer()
                        Button { step(+1) } label: { Label("Next", systemImage: "chevron.down") }.disabled(index + 1 >= letters.count)
                    }
                    .buttonStyle(.borderless).font(AppFont.body)
                }
            }
            .onAppear { store.setRead(account.key, letter.id, true) }
            .onChange(of: id) { _, now in store.setRead(account.key, now, true) }
            .sheet(item: $moving) { letter in MoveLetterSheet(account: account, letter: letter) }
            .navigationDestination(item: $profileKey) { key in ProfileLoader(key: key) }
            #if os(iOS)
            .fullScreenCover(item: $fullScreen) { letter in LetterFullScreen(account: account, letter: letter) }
            #else
            .sheet(item: $fullScreen) { letter in LetterFullScreen(account: account, letter: letter) }
            #endif
        }
    }

    private func step(_ by: Int, orClose: Bool = false) {
        guard let index else { return }
        let next = index + by
        if letters.indices.contains(next) { id = letters[next].id } else if orClose { dismiss() }
    }
}

/// GV-117: one letter, full screen, with Reply (when it can be answered) and Done.
private struct LetterFullScreen: View {
    @Environment(\.dismiss) private var dismiss
    let account: MailAccount
    let letter: MailMessage

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(letter.from.isEmpty ? "No name" : letter.from).font(AppFont.heading)
                    Text(letter.sent?.formatted(date: .complete, time: .shortened) ?? "").font(AppFont.body).foregroundStyle(.secondary)
                    Text(letter.text).font(AppFont.body).fixedSize(horizontal: false, vertical: true)
                        #if !os(tvOS)
                        .textSelection(.enabled)
                        #endif
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .navigationTitle(letter.tag.isEmpty ? account.name : letter.tag)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                if let reply = account.reply, !letter.replyTo.isEmpty {
                    ToolbarItem(placement: .confirmationAction) {
                        Button { dismiss(); reply(letter) } label: { Label("Reply", systemImage: "arrowshape.turn.up.left.fill") }
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 480)
        #endif
    }
}
