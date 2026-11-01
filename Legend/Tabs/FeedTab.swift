//
//  FeedTab.swift
//  Legend
//
//  Your home page: your profile on top, your feed below. It's the same page everyone else sees when they open you.
//  REM: his words, 2026-11-01: "the 'feed' tab should exist as the users 'home page'" · "build the feed and profile two
//  frames". (Before this, Feed was a planned row for the main message base, Renegade's MA; that lives in the Message
//  Menu as Message Bases.)

import SwiftUI

struct FeedTab: View {
    @EnvironmentObject private var session: Session

    var body: some View {
        MenuFrame(page: "Feed") {
            if let me = session.me {
                ProfileFrame(caller: me)
                FeedFrame(caller: me)
            } else {
                Section { ProgressView() }
            }
        }
    }
}
