//
//  CommunityNotes.swift
//  Legend
//
//  Community Notes on feed posts. REM: his words, 2026-11-02: "community notes? is that a possibility?" → "yes build it
//  moderators too". Rules are in Board.swift (MARK: Community Notes); who may write, rate and moderate is in Security Levels.
//  Notes are anonymous, like X's: readers see the note, not who wrote it.
//  REM: his words, 2026-11-02: "ananymoty to users NOT sysops or moderators, anonomous posters take things to the xtreme in
//  the fine print or ULA it should be mentioned that moderators and sysops may or may not see past anonymous posts to
//  maintin safety and security of the system". So whoever passes Moderate Community Notes sees the writer's handle.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

/// A note that's showing, under its post.
struct CommunityNoteBox: View {
    let note: Board.CommunityNote

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Community note", systemImage: "person.2.fill").font(AppFont.bodyBold)
            Text(note.text).font(AppFont.body)
            Text(note.decision == .approve ? "Approved by a moderator" : "\(note.helpful.count) found this helpful")
                .font(AppFont.body).foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.12)))
    }
}

/// Every note on one post: rate, write, and (moderators) approve or remove.
struct PostNotes: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    let post: Board.Post
    @State var notes: [Board.CommunityNote]
    @State private var draft = ""
    @State private var working = false
    @State private var problem: String?
    /// Writers' handles, loaded only for moderators.
    @State private var handles: [String: String] = [:]

    private var canWrite: Bool { session.can(.writeNotes) }
    private var canModerate: Bool { session.can(.moderateNotes) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(post.text).font(AppFont.body)
                } header: { header("The post") }

                Section {
                    let visible = notes.filter { $0.decision != .remove || canModerate || $0.author == session.myKey }
                    if visible.isEmpty {
                        EmptyLine("No community notes on this post yet.", icon: "note.text")
                    }
                    ForEach(visible) { note in row(note) }
                } header: { header("Community Notes") } footer: {
                    Text("A community note shows under the post once \(Board.noteThreshold) people rate it Helpful and more find it helpful than not, or a moderator approves it.")
                        .font(AppFont.body)
                }

                #if !os(tvOS)
                if canWrite {
                    Section {
                        TextField("Add context people might want to know", text: $draft, axis: .vertical)
                            .font(AppFont.body).lineLimit(3...8)
                        Button { run { try await write() } } label: {
                            HStack { Text("Add Community Note").font(AppFont.bodyBold); Spacer(); if working { ProgressView() } }
                        }
                        .disabled(working || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    } header: { header("Write a Community Note") } footer: {
                        Text("Community notes are anonymous to other crew members. Moderators and the head coach may see who wrote one, to keep the crew safe. Stick to facts and sources.")
                            .font(AppFont.finePrint).fixedSize(horizontal: false, vertical: true)
                    }
                }
                #endif

                if let problem { Section { Text(problem).font(AppFont.body).foregroundStyle(.red) } }
            }
            .navigationTitle("Community Notes")
            .task {
                if notes.isEmpty, let key = session.myKey, let info = session.system {
                    notes = (try? await Board.notes(forPosts: [post.id], info: info, myKey: key)[post.id]) ?? []
                }
                guard canModerate, let all = try? await Board.allCallers() else { return }
                handles = Dictionary(all.map { ($0.id, $0.handle) }, uniquingKeysWith: { a, _ in a })
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func row(_ note: Board.CommunityNote) -> some View {
        let mine = note.author == session.myKey
        let rating: Bool? = note.helpful.contains(session.myKey ?? "") ? true : note.notHelpful.contains(session.myKey ?? "") ? false : nil
        return VStack(alignment: .leading, spacing: 8) {
            Text(note.text).font(AppFont.body)
            if canModerate {
                Text("Written by \(mine ? "you" : handles[note.author] ?? "a crew member") · only moderators see this")
                    .font(AppFont.body).foregroundStyle(.orange)
            }
            Text(status(note)).font(AppFont.body).foregroundStyle(.secondary)
            Text("Helpful \(note.helpful.count) · Not helpful \(note.notHelpful.count)")
                .font(AppFont.body).foregroundStyle(.secondary)
            HStack(spacing: 16) {
                if canWrite && !mine {
                    Button(rating == true ? "Helpful ✓" : "Helpful") { run { try await rate(note, rating == true ? nil : true) } }
                    Button(rating == false ? "Not helpful ✓" : "Not helpful") { run { try await rate(note, rating == false ? nil : false) } }
                }
                if mine {
                    Button("Delete", role: .destructive) { run { try await Board.deleteNote(note.id); notes.removeAll { $0.id == note.id } } }
                }
            }
            .buttonStyle(.borderless).font(AppFont.body).disabled(working)
            if canModerate {
                HStack(spacing: 16) {
                    Button("Approve") { run { try await decide(note, .approve) } }
                    Button("Remove", role: .destructive) { run { try await decide(note, .remove) } }
                    if note.decision != nil { Button("Clear") { run { try await decide(note, nil) } } }
                }
                .buttonStyle(.borderless).font(AppFont.bodyBold).disabled(working)
            }
        }
        .padding(.vertical, 4)
    }

    private func status(_ note: Board.CommunityNote) -> String {
        switch note.decision {
        case .approve: return "Showing: approved by a moderator"
        case .remove: return "Removed by a moderator"
        case nil: return note.isShown ? "Showing" : "Needs more ratings"
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
    }

    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            working = true; problem = nil
            do { try await work() } catch { problem = Board.explain(error) }
            working = false
        }
    }

    private func reload() async throws {
        guard let key = session.myKey, let info = session.system else { return }
        notes = try await Board.notes(forPosts: [post.id], info: info, myKey: key)[post.id] ?? []
    }

    private func write() async throws {
        guard let key = session.myKey else { return }
        let text = String(draft.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        try await Board.writeNote(text, on: post.id, myKey: key)
        session.log("%UN wrote a community note on \(post.handle)'s post: \"\(String(text.prefix(120)))\"")
        draft = ""
        try await reload()
    }

    private func rate(_ note: Board.CommunityNote, _ helpful: Bool?) async throws {
        guard let key = session.myKey else { return }
        try await Board.rateNote(note.id, helpful: helpful, myKey: key)
        if let i = notes.firstIndex(where: { $0.id == note.id }) {
            notes[i].helpful.remove(key); notes[i].notHelpful.remove(key)
            if helpful == true { notes[i].helpful.insert(key) } else if helpful == false { notes[i].notHelpful.insert(key) }
        }
    }

    private func decide(_ note: Board.CommunityNote, _ decision: Board.NoteDecision?) async throws {
        guard let key = session.myKey else { return }
        try await Board.decideNote(note.id, decision, myKey: key)
        session.log(decision == .approve ? "%UN approved a community note" : decision == .remove ? "%UN removed a community note" : "%UN cleared a community note decision")
        if let i = notes.firstIndex(where: { $0.id == note.id }) { notes[i].decision = decision }
    }
}

/// Feed → Community Notes Requested (note writers): posts users asked to have a community note on, most asked first.
/// REM: LF-008, his words (Legend 175): "No plus sign to create new. What is this for?" · "'community notes' requested on a
/// REM: post" · "'notes' is too vague". So it's named Community Notes everywhere it shows, and the screen says what it's
/// REM: for. No + button: a community note is written on a post, from the post (his question, not a request for one).
struct NotesRequested: View {
    @EnvironmentObject private var session: Session
    @State private var rows: [(post: Board.Post, count: Int)]?
    @State private var notesFor: Board.Post?
    @State private var problem: String?

    var body: some View {
        MenuFrame(page: "Community Notes Requested") {
            Section {
                if let rows {
                    if rows.isEmpty { EmptyLine("No posts need a community note right now. When crew members flag a post as needing a community note, it shows up here.", icon: "tray") }
                    ForEach(rows, id: \.post.id) { row in
                        Button { notesFor = row.post } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(row.post.handle).font(AppFont.bodyBold)
                                Text(row.post.text).font(AppFont.body).lineLimit(4)
                                Text("Requested by \(row.count)").font(AppFont.body).foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } else if problem == nil {
                    ProgressView()
                }
            } footer: {
                Text("These are posts other crew members flagged as needing a community note. Open one to read its community notes or write one.").font(AppFont.body)
            }
            if let problem { Section { Text(problem).font(AppFont.body).foregroundStyle(.red) } }
        }
        .sheet(item: $notesFor, onDismiss: { Task { await load() } }) { post in
            PostNotes(post: post, notes: []).environmentObject(session)
        }
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        guard let key = session.myKey else { return }
        do {
            let asked = try await Board.noteRequests(myKey: key)
            let posts = try await Board.posts(ids: Array(asked.keys), myKey: key)
                .filter { !session.hidden.contains($0.author) }
            rows = posts.map { ($0, asked[$0.id]?.count ?? 0) }.sorted { $0.count > $1.count }
            problem = nil
        } catch {
            problem = Board.explain(error)
        }
    }
}
