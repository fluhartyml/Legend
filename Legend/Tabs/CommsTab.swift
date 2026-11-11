//
//  CommsTab.swift
//  Legend
//
//  Comms: private mail (Renegade's MM and ME), the Teleconference room and the FaceTime Directory.
//  REM: his finding, 2026-10-30: a message must open in a mail reader (from, date, the whole letter, Reply / Delete / Next),
//  never jump to the sender's profile.
//  REM: his feedback, build 56 (2026-11-02): "Can legend app have an IRC or realtime chat feature? I want FaceTime user
//  directories of something here" → "build both and include imessage".
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

struct CommsTab: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var inbox = InboxStore.shared

    var body: some View {
        MenuFrame(page: "Comms") {
            Section {
                // REM: amber 274: one Inbox for crew replies, announcements, join requests and answers, applications.
                NavigationLink { InboxScreen() } label: {
                    MenuRow(title: inbox.unread > 0 ? "Inbox (\(inbox.unread) new)" : "Inbox", icon: "tray.full.fill")
                }
                .accessibilityIdentifier("inbox")
                // REM: amber 100: Renegade's MM and ME are one Messages screen (Mail/Messages.swift).
                NavigationLink { MessagesScreen() } label: {
                    MenuRow(title: "Messages", icon: "bubble.left.and.bubble.right.fill")
                }
            }
            Section {
                if session.can(.teleconference) {
                    NavigationLink { Teleconference() } label: {
                        MenuRow(title: "Live Chat", icon: "bubble.left.and.bubble.right.fill")
                    }
                }
                NavigationLink { FaceTimeDirectory() } label: {
                    MenuRow(title: "FaceTime Directory", icon: "video.fill")
                }
            }
        }
    }
}

/// The board's chat room. Lines from the last 24 hours; new ones arrive every few seconds while it's open.
struct Teleconference: View {
    @EnvironmentObject private var session: Session
    @State private var lines: [Board.ChatLine] = []
    @State private var draft = ""
    @State private var sending = false
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                List {
                    if lines.isEmpty {
                        EmptyLine("Nobody has said anything today. Say hello.", icon: "bubble.left.and.bubble.right")
                    }
                    ForEach(lines.filter { !session.hidden.contains($0.author) }) { line in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(line.author == session.myKey ? "You" : line.handle).font(AppFont.bodyBold)
                                Spacer()
                                Text(line.posted.formatted(date: .omitted, time: .shortened))
                                    .font(AppFont.body).foregroundStyle(.secondary)
                            }
                            Text(line.text).font(AppFont.body)
                        }
                        .id(line.id)
                    }
                    if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
                }
                .onChange(of: lines.last?.id) { _, last in
                    if let last { withAnimation { proxy.scrollTo(last, anchor: .bottom) } }
                }
            }
            #if !os(tvOS)
            HStack {
                TextField("Say something", text: $draft, axis: .vertical)
                    .font(AppFont.body)
                    .lineLimit(1...4)
                    .onSubmit { Task { await send() } }
                    .accessibilityLabel("Your message")
                Button { Task { await send() } } label: {
                    if sending { ProgressView() } else { Image(systemName: "arrow.up.circle.fill").font(.title) }
                }
                .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Send")
            }
            .padding()
            #endif
        }
        .navigationTitle("Live Chat")
        .task {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    private func load() async {
        guard let key = session.myKey else { return }
        do {
            let fresh = try await Board.chatLines(since: Date().addingTimeInterval(-86_400), myKey: key)
            if fresh != lines { lines = fresh }
            problem = nil
        } catch {
            problem = Board.explain(error)
        }
    }

    private func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let key = session.myKey, let me = session.me else { return }
        sending = true
        do {
            try await Board.sayInChat(String(text.prefix(500)), handle: me.handle, myKey: key)
            session.log("%UN in Live Chat: \"\(String(text.prefix(120)))\"")
            draft = ""
            session.touchPresence()
            await load()
        } catch {
            problem = Board.explain(error)
        }
        sending = false
    }
}

/// Everyone who listed a FaceTime / iMessage address in Settings, with their Online Now status.
struct FaceTimeDirectory: View {
    @EnvironmentObject private var session: Session
    @Environment(\.openURL) private var openURL
    @State private var callers: [Caller]?
    @State private var presence: [String: Board.Presence] = [:]
    @State private var problem: String?

    var body: some View {
        MenuFrame(page: "FaceTime Directory") {
            Section {
                if let callers {
                    if callers.isEmpty {
                        EmptyLine("Nobody is listed yet. Add your address in Profile → Settings.", icon: "envelope")
                    }
                    ForEach(callers) { caller in row(caller) }
                } else if problem == nil {
                    ProgressView()
                }
            } footer: {
                Text("Crew members who listed a FaceTime and iMessage address in Settings.").font(AppFont.body)
            }
            if let problem { Section { Text(problem).font(AppFont.body).foregroundStyle(.red) } }
        }
        .refreshable { await load() }
        .task { await load() }
    }

    private func row(_ caller: Caller) -> some View {
        let here = presence[caller.id]
        let on = (here?.isOnline ?? false) && session.showsOnline(caller)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                CallerAvatar(key: caller.id, size: 36)
                Text(caller.id == session.myKey ? "\(caller.handle) (you)" : caller.handle).font(AppFont.bodyBold)
                if on { Text("on now").font(AppFont.body).foregroundStyle(.green) }
            }
            if let status = here?.status, !status.isEmpty, session.showsOnline(caller) {
                Text(status).font(AppFont.body).foregroundStyle(.secondary)
            }
            #if !os(tvOS)
            if let address = caller.contactAddress, caller.id != session.myKey {
                // REM: his word, 2026-11-02: "legend can be a initiiator or auto dialer of sorts opening apple apps that handle
                // chats facetimes or telephone calls emails and texting". Legend only starts it; Apple's app does the rest.
                let isEmail = address.contains("@")
                HStack(spacing: 16) {
                    contactButton("FaceTime", icon: "video.fill", url: "facetime:\(address)")
                    contactButton("Audio", icon: "phone.badge.waveform.fill", url: "facetime-audio:\(address)")
                    contactButton("Message", icon: "message.fill", url: "sms:\(address)")
                    if isEmail {
                        contactButton("Email", icon: "envelope.fill", url: "mailto:\(address)")
                    } else {
                        #if os(iOS)
                        contactButton("Call", icon: "phone.fill", url: "tel:\(address)")
                        #endif
                    }
                }
            }
            #endif
        }
        .padding(.vertical, 4)
    }

    private func contactButton(_ title: String, icon: String, url: String) -> some View {
        Button {
            let cleaned = url.replacingOccurrences(of: " ", with: "")
            if let link = URL(string: cleaned) { openURL(link) }
        } label: {
            Label(title, systemImage: icon).font(AppFont.body)
        }
        .buttonStyle(.borderless)
        .labelStyle(.iconOnly)
        .accessibilityLabel(title)
    }

    private func load() async {
        do {
            let listed = try await Board.allCallers()
                .filter { $0.contactAddress != nil && !session.hidden.contains($0.id) }
                .sorted { $0.handle.localizedCompare($1.handle) == .orderedAscending }
            presence = (try? await Board.presences(listed.map(\.id))) ?? [:]
            callers = listed
            problem = nil
        } catch {
            problem = Board.explain(error)
        }
    }
}
