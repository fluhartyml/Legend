//
//  UserPage.swift
//  Legend
//
//  A user's page: two frames. The upper frame is their profile; the lower frame is their feed, every post they've made,
//  newest first. Your Feed tab is your own page, and anyone who opens you from the User List sees the same page.
//  REM: his words, 2026-11-01: "the 'feed' tab should exist as the users 'home page' what ever the user sees on their
//  homepage in the feed is also shown on their public home page" · "a profile you could imagine as two frames, an upper
//  and a lower. the upper shows the users profile and the lower shows the user feed" · "if a user created a post it
//  would automatically embed in the users feed" · "build the feed and profile two frames".

import SwiftUI

/// The upper frame: who they are. Only what everyone on the board may see.
struct ProfileFrame: View {
    @EnvironmentObject private var session: Session
    let caller: Caller

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(caller.handle).font(AppFont.title)
                if !caller.realName.isEmpty { Text(caller.realName).font(AppFont.body).foregroundStyle(.secondary) }
                if session.system?.sysop == caller.id {
                    Text("Sysop").font(AppFont.bodyBold)
                } else if session.system?.coSysops.contains(caller.id) == true {
                    Text("Co-Sysop").font(AppFont.bodyBold)
                }
                if let since = caller.applied {
                    Text("On the system since \(since.formatted(date: .long, time: .omitted))")
                        .font(AppFont.body).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Profile").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
    }
}

/// The lower frame: their feed. On your own page it also holds the box you post from.
struct FeedFrame: View {
    @EnvironmentObject private var session: Session
    let caller: Caller
    @State private var posts: [Board.Post] = []
    @State private var loading = true
    @State private var draft = ""
    @State private var working = false
    @State private var problem: String?

    private var isMe: Bool { caller.id == session.myKey }

    var body: some View {
        if isMe {
            Section {
                TextField(text: $draft, prompt: Text("What's new?").foregroundStyle(.secondary), axis: .vertical) {
                    Text("New post")
                }
                .font(AppFont.body)
                .lineLimit(3...10)
                Button { Task { await post() } } label: {
                    HStack {
                        Text("Post").font(AppFont.bodyBold)
                        Spacer()
                        if working { ProgressView() }
                    }
                }
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || working)
            } header: {
                Text("New post").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                Text("Your posts show here and on your public page.").font(AppFont.body).foregroundStyle(.primary)
            }
        }
        Section {
            if session.blocked.contains(caller.id) {
                Text("You've blocked \(caller.handle), so their posts are hidden.").font(AppFont.body).foregroundStyle(.secondary)
            } else if loading {
                ProgressView()
            } else if posts.isEmpty {
                Text(isMe ? "You haven't posted yet." : "\(caller.handle) hasn't posted yet.")
                    .font(AppFont.body).foregroundStyle(.secondary)
            } else {
                ForEach(posts) { post in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(post.text).font(AppFont.body)
                        Text(post.posted?.formatted(date: .abbreviated, time: .shortened) ?? "")
                            .font(AppFont.body).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                    // REM: tvOS has no swipe actions; there the long-press menu below deletes.
                    #if !os(tvOS)
                    .swipeActions {
                        if isMe {
                            Button(role: .destructive) { Task { await delete(post) } } label: { Text("Delete") }
                        }
                    }
                    #endif
                    .contextMenu {
                        if isMe {
                            Button(role: .destructive) { Task { await delete(post) } } label: { Text("Delete") }
                        }
                    }
                }
            }
            if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
        } header: {
            Text("Feed").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
        .task(id: caller.id) { await load() }
    }

    private func load() async {
        guard let myKey = session.myKey else { loading = false; return }
        do {
            posts = try await Board.posts(by: caller.id, myKey: myKey)
            problem = nil
        } catch {
            problem = Board.explain(error)
        }
        loading = false
    }

    private func post() async {
        guard let myKey = session.myKey else { return }
        working = true
        problem = nil
        do {
            try await Board.post(draft.trimmingCharacters(in: .whitespacesAndNewlines), handle: caller.handle, myKey: myKey)
            draft = ""
            // REM: CloudKit's query index can lag a new record by a moment, so the new post is shown straight away.
            let fresh = try await Board.posts(by: caller.id, myKey: myKey)
            posts = fresh
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }

    private func delete(_ post: Board.Post) async {
        do {
            try await Board.deletePost(post.id)
            posts.removeAll { $0.id == post.id }
        } catch {
            problem = Board.explain(error)
        }
    }
}
