//
//  ProfileTab.swift
//  Legend
//
//  Your page, two frames: your profile on top (edits in place), your personal feed below (you, plus the people you follow
//  whose switch is on). Between them: new followers, Followers / Following, and the settings that belong to you.
//  REM: his word, 2026-10-30: a profile is "a design language" shared by users, events, challenges and groups.
//  REM: his words, 2026-11-02: "the profile being in two frames the top frame being the actual profile being editable in
//  place and the feed underneath. i want that feed to be that users \"personal\" feed of only her and her friends she
//  follows" · "yes build it in legend first".

import SwiftUI

struct ProfileTab: View {
    @EnvironmentObject private var session: Session
    @State private var email: String?
    @State private var callers: [String: Caller] = [:]

    var body: some View {
        MenuFrame(page: "Profile") {
            if let me = session.me {
                ProfileFrame(caller: me)
                Section {
                    VStack(alignment: .leading, spacing: 2) {
                        if let email {
                            // REM: only you see this; it lives in your private iCloud database.
                            Text(email).font(AppFont.body).foregroundStyle(.secondary)
                        }
                        if !me.flags.isEmpty {
                            Text("Flags \(me.flags.joined(separator: " "))").font(AppFont.body).monospaced()
                        }
                        Text("Level \(session.level) · \(session.table.name(for: session.level))\(session.title.isEmpty ? "" : " · " + session.title)")
                            .font(AppFont.body)
                        Text(session.isSysop ? "Sysop" : session.isValidated ? "Validated user" : "Waiting for the Sysop to validate you")
                            .font(AppFont.body)
                    }
                    .padding(.vertical, 4)
                }
                NewFollowersSection(callers: callers)
                Section {
                    NavigationLink { FollowList(side: .followers, callers: callers) } label: {
                        HStack {
                            MenuRow(title: "Followers", icon: "person.2.fill")
                            Text("\(session.followers.subtracting(session.hidden).count)")
                                .font(AppFont.body).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                    NavigationLink { FollowList(side: .following, callers: callers) } label: {
                        HStack {
                            MenuRow(title: "Following", icon: "person.crop.circle.badge.checkmark")
                            Text("\(session.following.keys.filter { !session.hidden.contains($0) }.count)")
                                .font(AppFont.body).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
                Section {
                    PlannedRow(title: "Your Stats", icon: "person.crop.circle.fill", renegade: "OB")
                    // REM: his word, 2026-11-01: conferences by ZIP code, read once, never tracked.
                    NavigationLink { ZipCodeScreen() } label: {
                        HStack {
                            MenuRow(title: "ZIP Code", icon: "mappin.circle.fill")
                            if let zip = me.zip { Text(zip).font(AppFont.body).foregroundStyle(.secondary).monospacedDigit() }
                        }
                    }
                    PlannedRow(title: "Settings", icon: "gearshape")
                    PlannedRow(title: "About", icon: "info.circle")
                    Button { session.logoff() } label: {
                        MenuRow(title: "Logoff", icon: "rectangle.portrait.and.arrow.right", renegade: "HC")
                    }
                }
                FeedFrame(kind: .personal)
            } else {
                Section { ProgressView() }
            }
        }
        .refreshable { await reload() }
        .task {
            email = await Board.myEmail()
            await reload()
        }
    }

    private func reload() async {
        await session.loadFriends()
        if let all = try? await Board.allCallers() {
            callers = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        }
    }
}
