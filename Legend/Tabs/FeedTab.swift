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

    var body: some View {
        MenuFrame(page: "Feed") {
            if session.me != nil {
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
                    .id(following)
            } else {
                Section { ProgressView() }
            }
        }
        .refreshable { await session.loadFriends() }
    }
}
