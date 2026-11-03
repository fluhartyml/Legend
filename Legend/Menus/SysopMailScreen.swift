//
//  SysopMailScreen.swift
//  Legend
//
//  Sysop Mail: every Contact the Sysop letter and Suggestion Box idea, newest first. The Sysop's alone.
//  REM: his word, 2026-10-30: a contact form for "the user has been banned by a co sysop". Only the Sysop reads these.
//  REM: his feedback, build 56 (2026-11-02): "The sysop messages should be displayed an organized like apple mail does
//  with emails that open and are replied to". So: an inbox (unread dot, sender, preview, date) → a reader (From, date,
//  the whole letter, Reply / Delete / Previous / Next), the same shape as his 2026-10-30 mail reader rule.
//  Read and Deleted are kept on the Sysop's device: CloudKit lets only a letter's writer delete it.

import SwiftUI

/// Read and deleted letters, by id, on this device.
@MainActor final class SysopMailState: ObservableObject {
    static let shared = SysopMailState()
    @Published var read: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "sysopMailRead") ?? [])
    @Published var deleted: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "sysopMailDeleted") ?? [])

    func markRead(_ id: String) {
        read.insert(id); UserDefaults.standard.set(Array(read), forKey: "sysopMailRead")
    }
    func markUnread(_ id: String) {
        read.remove(id); UserDefaults.standard.set(Array(read), forKey: "sysopMailRead")
    }
    func delete(_ id: String) {
        deleted.insert(id); UserDefaults.standard.set(Array(deleted), forKey: "sysopMailDeleted")
    }
    func restore(_ id: String) {
        deleted.remove(id); UserDefaults.standard.set(Array(deleted), forKey: "sysopMailDeleted")
    }
}

struct SysopMailScreen: View {
    enum Box: String, CaseIterable { case inbox = "Inbox", suggestions = "Suggestions", deleted = "Deleted" }

    @EnvironmentObject private var session: Session
    @ObservedObject private var state = SysopMailState.shared
    @State private var mail: [Board.SysopMail] = []
    @State private var loading = true
    @State private var problem: String?
    @State private var box: Box = .inbox

    private var shown: [Board.SysopMail] {
        switch box {
        case .inbox: return mail.filter { !state.deleted.contains($0.id) }
        case .suggestions: return mail.filter { $0.isSuggestion && !state.deleted.contains($0.id) }
        case .deleted: return mail.filter { state.deleted.contains($0.id) }
        }
    }

    var body: some View {
        MenuFrame(page: "Sysop Mail") {
            if !session.isSysop {
                Section { Text("Only the Sysop reads Sysop Mail.").font(AppFont.body) }
            } else {
                Section {
                    Picker("Mailbox", selection: $box) {
                        ForEach(Box.allCases, id: \.self) { b in Text(b.rawValue).tag(b) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                }
                Section {
                    if loading {
                        ProgressView()
                    } else if shown.isEmpty && problem == nil {
                        Text(box == .deleted ? "Nothing deleted." : "No letters.").font(AppFont.body).foregroundStyle(.secondary)
                    }
                    ForEach(shown) { letter in
                        NavigationLink {
                            SysopLetterReader(letters: shown, id: letter.id)
                        } label: {
                            row(letter)
                        }
                        // REM: his word, 2026-11-02: "its the workflow / muscle memory" — Mail's swipes.
                        #if !os(tvOS)
                        .swipeActions(edge: .trailing) {
                            if state.deleted.contains(letter.id) {
                                Button { state.restore(letter.id) } label: { Label("Inbox", systemImage: "tray.and.arrow.up") }.tint(.blue)
                            } else {
                                Button(role: .destructive) { state.delete(letter.id) } label: { Label("Delete", systemImage: "trash") }
                            }
                        }
                        .swipeActions(edge: .leading) {
                            let isRead = state.read.contains(letter.id)
                            Button { isRead ? state.markUnread(letter.id) : state.markRead(letter.id) } label: {
                                Label(isRead ? "Unread" : "Read", systemImage: isRead ? "envelope.badge" : "envelope.open")
                            }
                            .tint(.blue)
                        }
                        #endif
                    }
                } footer: {
                    let unread = mail.filter { !state.read.contains($0.id) && !state.deleted.contains($0.id) }.count
                    Text(unread == 0 ? "All read." : "\(unread) unread.").font(AppFont.body)
                }
            }
            if let problem {
                Section { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            }
        }
        .refreshable { await load() }
        .task { if loading { await load() } }
    }

    private func row(_ letter: Board.SysopMail) -> some View {
        let unread = !state.read.contains(letter.id)
        return HStack(alignment: .top, spacing: 10) {
            Circle().fill(unread ? Color.blue : Color.clear).frame(width: 10, height: 10).padding(.top, 7)
                .accessibilityLabel(unread ? "Unread" : "")
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(letter.from.isEmpty ? "No name" : letter.from)
                        .font(unread ? AppFont.bodyBold : AppFont.body)
                    Spacer()
                    Text(letter.sent.map { Self.when($0) } ?? "").font(AppFont.body).foregroundStyle(.secondary)
                }
                Text(letter.isSuggestion ? "Suggestion" : "Contact the Sysop").font(AppFont.body).foregroundStyle(.secondary)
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

    private func load() async {
        guard session.isSysop else { loading = false; return }
        problem = nil
        do {
            mail = try await Board.sysopMail()
        } catch {
            problem = Board.explain(error)
        }
        loading = false
    }
}

/// One letter, opened: From, date, the whole letter; Reply, Delete, Mark Unread, Previous / Next.
private struct SysopLetterReader: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var state = SysopMailState.shared
    let letters: [Board.SysopMail]
    @State var id: String

    private var index: Int? { letters.firstIndex { $0.id == id } }

    var body: some View {
        if let index {
            let letter = letters[index]
            MenuFrame(page: letter.isSuggestion ? "Suggestion" : "Sysop Mail") {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(letter.from.isEmpty ? "No name" : letter.from).font(AppFont.heading)
                        if !letter.replyTo.isEmpty {
                            Text(letter.replyTo).font(AppFont.body).foregroundStyle(.secondary)
                        }
                        Text(letter.sent?.formatted(date: .complete, time: .shortened) ?? "").font(AppFont.body).foregroundStyle(.secondary)
                    }
                    Text(letter.text).font(AppFont.body).fixedSize(horizontal: false, vertical: true)
                        #if !os(tvOS)
                        .textSelection(.enabled)
                        #endif
                }
                Section {
                    #if !os(tvOS)
                    if !letter.replyTo.isEmpty {
                        Button { reply(letter) } label: { Label("Reply", systemImage: "arrowshape.turn.up.left.fill").font(AppFont.bodyBold) }
                    }
                    #endif
                    Button { state.markUnread(letter.id); dismiss() } label: {
                        Label("Mark as Unread", systemImage: "envelope.badge").font(AppFont.body)
                    }
                    if state.deleted.contains(letter.id) {
                        Button { state.restore(letter.id) } label: { Label("Move to Inbox", systemImage: "tray.and.arrow.up").font(AppFont.body) }
                    } else {
                        Button(role: .destructive) { state.delete(letter.id); move(+1, orClose: true) } label: {
                            Label("Delete", systemImage: "trash").font(AppFont.body)
                        }
                    }
                }
                Section {
                    HStack {
                        Button { move(-1) } label: { Label("Previous", systemImage: "chevron.up") }.disabled(index == 0)
                        Spacer()
                        Text("\(index + 1) of \(letters.count)").font(AppFont.body).foregroundStyle(.secondary)
                        Spacer()
                        Button { move(+1) } label: { Label("Next", systemImage: "chevron.down") }.disabled(index + 1 >= letters.count)
                    }
                    .buttonStyle(.borderless).font(AppFont.body)
                }
            }
            .onAppear { state.markRead(letter.id) }
            .onChange(of: id) { _, now in state.markRead(now) }
        }
    }

    private func move(_ step: Int, orClose: Bool = false) {
        guard let index else { return }
        let next = index + step
        if letters.indices.contains(next) { id = letters[next].id } else if orClose { dismiss() }
    }

    private func reply(_ letter: Board.SysopMail) {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = letter.replyTo
        parts.queryItems = [URLQueryItem(name: "subject", value: "Re: your message to \(System.name)"),
                            URLQueryItem(name: "body", value: "\n\n> " + letter.text.replacingOccurrences(of: "\n", with: "\n> "))]
        if let url = parts.url { openURL(url) }
    }
}
