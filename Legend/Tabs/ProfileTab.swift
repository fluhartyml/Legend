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
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

// REM: MAPPED WITH HIM 2026-11-14 (in chat, before any coding): each user has ONE home page with two views — the PUBLIC
// REM: view (what other members see: UserPage, profile on top, then their timeline, public or friends only) and the
// REM: OWNER'S private view, which is the Profile tab: "the owners private view is the profile page because only the user
// REM: can see their profile tab". Home is the accountability tab and the default; Profile is the social one (RootTabs).
import SwiftUI

struct ProfileTab: View {
    @EnvironmentObject private var session: Session
    @State private var email: String?
    @State private var callers: [String: Caller] = [:]
    @AppStorage("profileFeedOthers") private var showOthers = false
    @State private var posted = 0

    var body: some View {
        MenuFrame(page: "Profile") {
            if let me = session.me {
                ProfileFrame(caller: me)
                NewPostButton(posted: $posted)
                Section {
                    VStack(alignment: .leading, spacing: 2) {
                        if let email {
                            // REM: only you see this; it lives in your private iCloud database.
                            Text(email).font(AppFont.body).foregroundStyle(.secondary)
                        }
                        // REM: flags stay discreet (his word 2026-11-02): only the Sysop sees their own here.
                        if session.isSysop, !me.flags.isEmpty {
                            Text("Flags \(me.flags.joined(separator: " "))").font(AppFont.body).monospaced()
                        }
                        Text("Level \(session.level) · \(session.table.name(for: session.level))\(session.title.isEmpty ? "" : " · " + session.title)")
                            .font(AppFont.body)
                        Text(session.isSysop ? "Head Coach" : session.isValidated ? "Member" : "Verified with Apple\(me.zipVerified ? " and location" : "")")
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
                    // REM: his "build your stats and keep the codes" (2026-11-02).
                    NavigationLink { YourStats() } label: {
                        MenuRow(title: "Your Stats", icon: "person.crop.circle.fill", renegade: "OB")
                    }
                    // REM: his word, 2026-11-01: conferences by ZIP code, read once, never tracked.
                    NavigationLink { ZipCodeScreen() } label: {
                        HStack {
                            MenuRow(title: "ZIP Code", icon: "mappin.circle.fill")
                            if let zip = me.zip { Text(zip).font(AppFont.body).foregroundStyle(.secondary).monospacedDigit() }
                        }
                    }
                    // REM: his feedback, build 56 (2026-11-02): "Settings and about are dead buttons what are they supposed to
                    // do?" → "this is a user related settings" · "all of them".
                    NavigationLink { CallerSettings() } label: { MenuRow(title: "Settings", icon: "gearshape") }
                    NavigationLink { AboutLegend() } label: { MenuRow(title: "About", icon: "info.circle") }
                    Button { session.logoff() } label: {
                        MenuRow(title: "Logoff", icon: "rectangle.portrait.and.arrow.right", renegade: "HC")
                    }
                }
                // REM: his words, 2026-11-02: "the personal feed on the users page should have two tabs too personal posts
                // and other posts" → "my posts | my posts with others?". My Posts = your own; My Posts with Others = yours plus
                // people you follow (switch on), both with the post box.
                Section {
                    Picker("Your feed", selection: $showOthers) {
                        Text("My Posts").tag(false)
                        Text("My Posts with Others").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                }
                FeedFrame(kind: showOthers ? .personal : .page(me))
                    .id("\(showOthers)-\(posted)")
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
