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

    var body: some View {
        MenuFrame(page: "Feed") {
            if session.me != nil {
                FeedFrame(kind: .everyone)
            } else {
                Section { ProgressView() }
            }
        }
        .refreshable { await session.loadFriends() }
    }
}
