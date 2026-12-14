//
//  YourStats.swift
//  Legend
//
//  Profile → Your Stats (Renegade's OB). REM: his feedback, build 56 (2026-11-02): "What is 'your stats' OB? What is OB?
//  What is it's source?" · "build your stats and keep the codes". Everything here is read from what Legend already
//  keeps; logons and last logon are counted on this device only (Legend has no server to count calls).
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

struct YourStats: View {
    @EnvironmentObject private var session: Session
    @State private var posts: [Board.Post]?
    @State private var userNumber: Int?

    var body: some View {
        MenuFrame(page: "Your Stats") {
            if let me = session.me {
                Section {
                    row("Crew member name", me.handle)
                    // REM: amber 250: the BBS user number, Sysop 01 (UserNumbers.swift).
                    if let userNumber { row("Crew member number", Board.numberText(userNumber)) }
                    if !me.realName.isEmpty { row("Real name", me.realName) }
                    row("Access level", "\(session.level) · \(session.table.name(for: session.level))")
                    if !session.title.isEmpty { row("Title", session.title) }
                    row("Status", session.isSysop ? "Head Coach" : session.isValidated ? "Member" : "Verified with Apple\(session.me?.zipVerified == true ? " and location" : "")")
                    // REM: Amber 03.005 (LOCKED), his words: "Survey for bbs words like but not limited to sysop and co sysop and update to rep crew nomenclature" -
                    // REM: "On the system since" is now "Crew member since"; Logons are Sign-ins.
                    if let since = me.applied { row("Crew member since", since.formatted(date: .long, time: .omitted)) }
                } header: { header("You") }
                Section {
                    row("Sign-ins", "\(session.logonCount)")
                    if let last = session.lastLogon { row("Last sign-in", last.formatted(date: .abbreviated, time: .shortened)) }
                } header: { header("Sign-ins") } footer: {
                    Text("Counted on this device.").font(AppFont.body)
                }
                Section {
                    if let posts {
                        row("Posts", "\(posts.count)")
                        if let last = posts.first?.posted { row("Last post", last.formatted(date: .abbreviated, time: .shortened)) }
                    } else {
                        ProgressView()
                    }
                    row("Followers", "\(session.followers.subtracting(session.hidden).count)")
                    row("Following", "\(session.following.keys.filter { !session.hidden.contains($0) }.count)")
                    row("Friends", "\(session.following.keys.filter { session.isFriend($0) && !session.hidden.contains($0) }.count)")
                } header: { header("Activity") }
                Section {
                    row("ZIP code", me.zip ?? "Not set")
                    // REM: his words, 2026-11-02: "those permission flgs come in handy for sysops. they can restrict a user with
                    // one letter modified on their account" — discreetly, so a caller never sees their own flags.
                    if session.isSysop { row("Flags", me.flags.isEmpty ? "None" : me.flags.joined(separator: " ")) }
                    row("Surveys taken", "\(me.surveysTaken.count)")
                } header: { header("Account") }
            } else {
                Section { ProgressView() }
            }
        }
        .task {
            guard let key = session.myKey else { return }
            userNumber = await Board.userNumber(of: key, sysop: session.system?.sysop)
            posts = (try? await Board.posts(by: key, myKey: key)) ?? []
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(AppFont.body)
            Spacer()
            Text(value).font(AppFont.bodyBold).multilineTextAlignment(.trailing).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func header(_ text: String) -> some View {
        Text(text).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
    }
}
