//
//  FollowLists.swift
//  Legend
//
//  "So and so is following you", and the lists of who follows you and whom you follow.
//  REM: his words, 2026-11-02: "someone can follow you without a friend request BUT the app should notify the user so and
//  so is following you that way you can follow them back ( mutual following is a friendship) or you can block them so you
//  are dead to each other". The notice lives on the Profile tab (with a badge on the tab) until you act on it or tap OK.

import SwiftUI

/// New followers, each with Follow back, Block, and OK.
struct NewFollowersSection: View {
    @EnvironmentObject private var session: Session
    let callers: [String: Caller]
    @State private var working: String?
    @State private var problem: String?

    private var shown: [Caller] {
        session.newFollowers.compactMap { callers[$0] }.sorted { $0.handle.localizedCompare($1.handle) == .orderedAscending }
    }

    var body: some View {
        if !shown.isEmpty {
            Section {
                ForEach(shown) { caller in
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(caller.handle) is following you").font(AppFont.bodyBold)
                        HStack(spacing: 16) {
                            if session.following[caller.id] == nil {
                                Button("Follow back") { Task { await act(caller) { try await session.setFollowing(caller.id, true) } } }
                                    .font(AppFont.body).buttonStyle(.borderedProminent).tint(ButtonBlue.filled)
                            }
                            Button("Block", role: .destructive) { Task { await act(caller) { try await session.setBlocked(caller.id, true) } } }
                                .font(AppFont.body).buttonStyle(.bordered)
                            Button("OK") { session.markFollowersSeen([caller.id]) }
                                .font(AppFont.body).buttonStyle(.bordered).tint(ButtonBlue.text)
                            if working == caller.id { ProgressView() }
                        }
                        .disabled(working != nil)
                    }
                    .padding(.vertical, 4)
                }
                if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            } header: {
                Text("New followers").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                Text("Follow back and you're friends. Block, and you're hidden from each other.").font(AppFont.body)
            }
        }
    }

    private func act(_ caller: Caller, _ work: () async throws -> Void) async {
        working = caller.id
        problem = nil
        do {
            try await work()
            session.markFollowersSeen([caller.id])
        } catch {
            problem = Board.explain(error)
        }
        working = nil
    }
}

/// Who follows you, or whom you follow. Tap anyone to open their page.
struct FollowList: View {
    enum Side { case followers, following }
    @EnvironmentObject private var session: Session
    let side: Side
    let callers: [String: Caller]

    private var keys: [String] {
        let all = side == .followers ? Array(session.followers) : Array(session.following.keys)
        return all.filter { !session.hidden.contains($0) && callers[$0] != nil }
            .sorted { (callers[$0]?.handle ?? "").localizedCompare(callers[$1]?.handle ?? "") == .orderedAscending }
    }

    var body: some View {
        MenuFrame(page: side == .followers ? "Followers" : "Following") {
            Section {
                if keys.isEmpty {
                    Text(side == .followers ? "Nobody follows you yet." : "You don't follow anyone yet. Find people in the Crew List.")
                        .font(AppFont.body).foregroundStyle(.secondary)
                }
                ForEach(keys, id: \.self) { key in
                    if let caller = callers[key] {
                        NavigationLink { UserCard(caller: caller) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(caller.handle).font(AppFont.bodyBold)
                                if session.isFriend(key) {
                                    Text("Friends").font(AppFont.body).foregroundStyle(.secondary)
                                } else if side == .following, session.following[key] == false {
                                    Text("Not in your feed").font(AppFont.body).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .onAppear { if side == .followers { session.markFollowersSeen(session.followers) } }
    }
}
