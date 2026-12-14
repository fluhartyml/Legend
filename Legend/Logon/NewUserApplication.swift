//
//  NewUserApplication.swift
//  Legend
//
//  The New User Information Menu (Renegade's NewUserInformationMenu, NEWUSERS.PAS): the application,
//  then the Sysop's new user survey (Renegade's NEWUSER.INF infoform), then it's sent.
//  REM: Renegade asks handle, real name, address, phone, birthdate and more. Legend asks only the first two,
//  Claude's pick for the first build; everything else is the Sysop's to ask in the survey.
//  REM: his idea, 2026-10-30: "on renegade the application was configurable by the sysop, i am thinking this is an
//  opporunity to create a survey engine and have the sysop configure a new user survey to ask 'interview' type questions".
//  REM: his complaint, 2026-10-30 ~09:5x: seven photo buttons stuffed into the old application was wrong. The picture and
//  banner come later in the profile popup, never here.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

struct NewUserApplication: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var systemName = SystemName.shared
    @State private var handle = ""
    @State private var realName = ""
    /// REM: Amber 03.008 (LOCKED), his words: "Crew members should only see one unless they opt in for both".
    @State private var sharesRealName = false
    @State private var survey = Survey()
    @State private var takingSurvey = false
    @State private var sending = false
    @State private var problem: String?
    /// REM: Amber 03.007 (LOCKED), his words: "it should let you skip this screen and look around or somryhing shouldnt it? but
    /// REM: not let you participate till applicaation is filled out and approved". Apple's guideline: let people explore before
    /// REM: they commit. "Not Now" opens a read-only look around.
    @State private var lookingAround = false

    private var ready: Bool {
        !handle.trimmingCharacters(in: .whitespaces).isEmpty && !realName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            if takingSurvey {
                SurveyRunner(survey: survey) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(systemName.name).font(AppFont.title)
                        BuildLine()
                        Text("New Crew Member Survey").font(AppFont.heading).foregroundStyle(.secondary)
                    }
                } onFinish: { result in
                    Task { await send(result) }
                }
                .overlay { if sending { ProgressView() } }
            } else {
                form
            }
        }
        .task {
            // REM: if the survey can't be read, the application still goes through without it.
            survey = (try? await session.newUserSurvey()) ?? Survey()
        }
    }

    private var form: some View {
        applicationForm
            .sheet(isPresented: $lookingAround) { LookAround() }
    }

    private var applicationForm: some View {
        MenuFrame(page: "New Crew Member Application") {
            Section {
                TextField("Crew member name", text: $handle)
                    .font(AppFont.body)
                    .capitalizeOnPhone(.words)
                    .autocorrectionDisabled()
            } header: {
                Text(Client.isRepCrew ? "Your user name on the app" : "Your name on the system").font(AppFont.body)
            }
            Section {
                // REM: Amber 03.011 (LOCKED), his words: "These text inputs should be title caps". Each word capitalized, marked as a
                // REM: name so iOS can offer AutoFill from the contact card, autocorrect off so names aren't changed.
                TextField("Real name", text: $realName)
                    .font(AppFont.body)
                    .textContentType(.name)
                    .capitalizeOnPhone(.words)
                    .autocorrectionDisabled()
            } header: {
                Text("Your real name").font(AppFont.body)
            } footer: {
                Text("Other crew members see only your user name. The head coach also sees your real name, to check your application.").font(AppFont.body)
            }
            Section {
                Toggle("Show my real name to other crew members", isOn: $sharesRealName).font(AppFont.body)
                    .accessibilityIdentifier("applicationShareRealName")
            } footer: {
                Text("Off by default. You can change this later in Settings.").font(AppFont.body)
            }
            Section {
                Button("Not Now") { lookingAround = true }
                    .font(AppFont.body)
                    .accessibilityIdentifier("applicationNotNow")
                    .accessibilityHint("Look around without applying. Joining and posting wait until your application is approved.")
            } footer: {
                Text("Look around first if you like. Taking part starts once the head coach approves your application.").font(AppFont.body)
            }
            Section {
                Button {
                    if survey.isEmpty {
                        Task { await send(SurveyResult()) }
                    } else {
                        takingSurvey = true
                    }
                } label: {
                    HStack {
                        Text(survey.isEmpty ? "Send Application" : "Next: New Crew Member Survey").font(AppFont.bodyBold)
                        Spacer()
                        if sending { ProgressView() }
                    }
                }
                .disabled(!ready || sending)
            } footer: {
                if let problem {
                    Text(problem).font(AppFont.body).foregroundStyle(.red)
                } else {
                    Text("The head coach reads every application and validates new crew members.").font(AppFont.body)
                }
            }
        }
    }

    private func send(_ result: SurveyResult) async {
        sending = true
        problem = nil
        do {
            try await session.apply(handle: handle.trimmingCharacters(in: .whitespaces),
                                    realName: realName.trimmingCharacters(in: .whitespaces),
                                    sharesRealName: sharesRealName,
                                    survey: result)
        } catch {
            // REM: on a failure, back to the form with the reason; the survey is taken again on the next try.
            problem = Board.explain(error)
            takingSurvey = false
        }
        sending = false
    }
}

/// Your application, opened again from Home until the Sysop validates you: filled in with what you sent.
/// REM: amber 247 (checklist #37, Rep Crew 49ba180 + 27de408), settled 2026-11-08: Rep Crew's features merge into Legend,
/// REM: "legend bbs is the tie breaker". His Rep Crew words, 2026-10-25: "yes add a cancel button it should show my
/// REM: application info as it was the first time i filled it out" · "it said (not now) that is a cancel". So Not Now
/// REM: closes without saving, and there's no separate Cancel.
/// REM: Legend's application is the handle and real name; it opens with what the board holds for you (session.me), so
/// REM: nothing new is stored. The survey part isn't repeated here: a survey left unfinished has its own Home row
/// REM: (Finish the New Crew Member Survey), and a finished one is the Sysop's to read.
struct YourApplication: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var handle = ""
    @State private var realName = ""
    @State private var sending = false
    @State private var problem: String?

    private var cleanHandle: String { handle.trimmingCharacters(in: .whitespaces) }
    private var cleanName: String { realName.trimmingCharacters(in: .whitespaces) }
    private var ready: Bool { !cleanHandle.isEmpty && !cleanName.isEmpty }
    private var changed: Bool { cleanHandle != session.me?.handle || cleanName != session.me?.realName }

    var body: some View {
        NavigationStack {
            MenuFrame(page: "Your Application") {
                Section {
                    TextField("Crew member name", text: $handle)
                        .font(AppFont.body)
                        .capitalizeOnPhone(.words)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("applicationHandle")
                } header: {
                    Text(Client.isRepCrew ? "Your user name on the app" : "Your name on the system").font(AppFont.body)
                }
                Section {
                    TextField("Real name", text: $realName)
                        .font(AppFont.body)
                        .textContentType(.name)
                        .capitalizeOnPhone(.words)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("applicationRealName")
                } header: {
                    Text("Your real name").font(AppFont.body)
                } footer: {
                    if let applied = session.me?.applied {
                        Text("Sent \(applied.formatted(date: .abbreviated, time: .omitted)). Other crew members see only your user name unless you turn on Show my real name in Settings.").font(AppFont.body)
                    }
                }
                Section {
                    Button { Task { await send() } } label: {
                        HStack {
                            Text("Send Changes").font(AppFont.bodyBold)
                            Spacer()
                            if sending { ProgressView() }
                        }
                    }
                    .disabled(!ready || !changed || sending)
                    .accessibilityIdentifier("applicationSend")
                    Button { dismiss() } label: {
                        Text("Not Now").font(AppFont.body)
                    }
                    .accessibilityIdentifier("applicationNotNow")
                } footer: {
                    if let problem {
                        Text(problem).font(AppFont.body).foregroundStyle(.red)
                    } else {
                        Text("Not Now closes it without saving. The head coach reads every application and validates new crew members.").font(AppFont.body)
                    }
                }
            }
        }
        .onAppear {
            handle = session.me?.handle ?? ""
            realName = session.me?.realName ?? ""
        }
    }

    private func send() async {
        sending = true
        problem = nil
        do {
            try await session.rename(handle: cleanHandle, realName: cleanName)
            dismiss()
        } catch {
            problem = Board.explain(error)
        }
        sending = false
    }
}


/// The read-only look around from "Not Now" on the application: public challenges to read, nothing to join, log or post.
/// REM: Amber 03.007 (LOCKED), his words: "it should let you skip this screen and look around or somryhing shouldnt it? but not
/// REM: let you participate till applicaation is filled out and approved". A standard row says to finish the application, with
/// REM: a button back to it. No Join button, no logging, no posting: SharedBoardScreen is opened with showsJoin off.
struct LookAround: View {
    @Environment(\.dismiss) private var dismiss
    @State private var listings: [SharedChallenge] = []
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Finish your application to take part.").font(AppFont.bodyBold)
                    Button("Back to My Application") { dismiss() }
                        .font(AppFont.body)
                        .accessibilityIdentifier("lookAroundBack")
                } footer: {
                    Text("Joining, logging and posting open up once the head coach approves your application.").font(AppFont.body)
                }
                Section {
                    if !loaded {
                        ProgressView()
                    } else if listings.isEmpty {
                        Text("No public challenges right now.").font(AppFont.body).foregroundStyle(.secondary)
                    }
                    ForEach(listings) { listing in
                        NavigationLink { SharedBoardScreen(challenge: listing, showsJoin: false) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(listing.title).font(AppFont.bodyBold)
                                Text("\(listing.leaderName.isEmpty ? "A member" : listing.leaderName) · \(listing.days) days")
                                    .font(AppFont.body).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                } header: {
                    Text("Public challenges").font(AppFont.body)
                }
            }
            .navigationTitle("Look Around")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            #endif
        }
        .task {
            let key = await SharedChallenges.crewKey() ?? ""
            listings = await SharedChallenges.publicChallenges(crewKey: key)
            loaded = true
        }
    }
}
