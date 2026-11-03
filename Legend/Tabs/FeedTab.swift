//
//  FeedTab.swift
//  Legend
//
//  The public feed: every public post on the system, newest first. Your own page (profile + personal feed) is the
//  Profile tab.
//  REM: his words, 2026-11-02: "i want the feed tab to be the public feed of everyone in the smitty bunch app or legend
//  app or the metephoracal bullitin board members". (Build 50 had Feed as your own page; that moved to Profile.)

import SwiftUI

struct FeedTab: View {
    @EnvironmentObject private var session: Session
    /// REM: his feedback, build 56 (2026-11-02): "The feed tab should have two feed tabs nested. Everything feeds and a
    /// people you follow feed".
    @AppStorage("feedTabFollowing") private var following = false
    @State private var posted = 0

    var body: some View {
        MenuFrame(page: "Feed") {
            if session.me != nil {
                NewPostButton(posted: $posted)
                Section {
                    Picker("Feed", selection: $following) {
                        Text("Everything").tag(false)
                        Text("Following").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                }
                if session.can(.writeNotes) {
                    Section {
                        NavigationLink { NotesRequested() } label: {
                            MenuRow(title: "Notes Requested", icon: "flag.fill")
                        }
                    }
                }
                FeedFrame(kind: following ? .following : .everyone)
                    .id("\(following)-\(posted)")
            } else {
                Section { ProgressView() }
            }
        }
        .refreshable { await session.loadFriends() }
    }
}

/// A big New Post button and its compose sheet, at the top of the Feed and Profile tabs.
/// REM: his feedback, build 57 (2026-11-02, as navyd1ver): "This post is burried and not conspicuous. It should be on the
/// feed tab and in the profile tab."
struct NewPostButton: View {
    @Binding var posted: Int
    @State private var composing = false

    var body: some View {
        #if !os(tvOS)
        Section {
            Button { composing = true } label: {
                Label("New Post", systemImage: "square.and.pencil")
                    .font(AppFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .listRowBackground(Color.clear)
        }
        .sheet(isPresented: $composing) { ComposePost { posted += 1 } }
        #endif
    }
}

#if !os(tvOS)
private struct ComposePost: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    let done: () -> Void
    @State private var text = ""
    @State private var working = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What's new?", text: $text, axis: .vertical).font(AppFont.body).lineLimit(4...12)
                } footer: {
                    Text(session.me?.feedPrivate == true
                         ? "Your posts show on your page and to your friends."
                         : "Your posts show on your page and in the Feed tab for everyone.")
                        .font(AppFont.body)
                }
                if let problem { Section { Text(problem).font(AppFont.body).foregroundStyle(.red) } }
            }
            .navigationTitle("New Post")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Post") { Task { await post() } }
                        .disabled(working || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func post() async {
        guard let key = session.myKey, let me = session.me else { return }
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        working = true
        do {
            try await Board.post(body, handle: me.handle, myKey: key)
            session.log("%UN posted: \"\(String(body.prefix(120)))\"")
            done()
            dismiss()
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }
}
#endif
