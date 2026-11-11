//
//  LastCallers.swift
//  Legend
//
//  Users Menu → Last Callers (Renegade's OL) and Online Now.
//  REM: his words, 2026-11-02: "incognito can show up in the last callers list but does not show up in the \"online now\"
//  list" · "the sysop however sees anyone wether in incognito mode or not" · "co sysops can see incognito too" · "acs 200
//  and above or a flag permission can see incognito users" (Security Levels → See Incognito) · "build last callers and
//  online now". A call is counted when the logon sequence finishes; one line per caller, their latest call.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

private struct CallerPresence: Identifiable {
    let caller: Caller
    let presence: Board.Presence
    var id: String { caller.id }
}

@MainActor private func loadPresence(_ session: Session) async throws -> [CallerPresence] {
    let callers = try await Board.allCallers().filter { !session.hidden.contains($0.id) }
    let presence = try await Board.presences(callers.map(\.id))
    return callers.compactMap { caller in presence[caller.id].map { CallerPresence(caller: caller, presence: $0) } }
}

struct LastCallers: View {
    @EnvironmentObject private var session: Session
    @State private var rows: [CallerPresence]?
    @State private var problem: String?

    var body: some View {
        MenuFrame(page: "Last Exercisers") {
            Section {
                if let rows {
                    let calls = rows.filter { $0.presence.lastLogon != nil }
                        .sorted { $0.presence.lastLogon! > $1.presence.lastLogon! }.prefix(25)
                    if calls.isEmpty { EmptyLine("No logons yet.", icon: "clock.arrow.circlepath") }
                    ForEach(Array(calls)) { row in
                        NavigationLink { UserCard(caller: row.caller) } label: {
                            HStack(spacing: 12) {
                                CallerAvatar(key: row.caller.id)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.caller.id == session.myKey ? "\(row.caller.handle) (you)" : row.caller.handle)
                                        .font(AppFont.bodyBold)
                                    Text(row.presence.lastLogon!.formatted(date: .abbreviated, time: .shortened))
                                        .font(AppFont.body).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } else if problem == nil {
                    ProgressView()
                }
            } footer: {
                Text("Each crew member's latest logon, newest first.").font(AppFont.body)
            }
            if let problem { Section { Text(problem).font(AppFont.body).foregroundStyle(.red) } }
        }
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        do { rows = try await loadPresence(session); problem = nil } catch { problem = Board.explain(error) }
    }
}

struct OnlineNow: View {
    @EnvironmentObject private var session: Session
    @State private var rows: [CallerPresence]?
    @State private var problem: String?
    @State private var status = ""
    @State private var savedStatus = ""
    @State private var saving = false

    var body: some View {
        MenuFrame(page: "Exercising Now") {
            Section {
                TextField("How are you? Up for a FaceTime? Grumpy?", text: $status)
                    .font(AppFont.body)
                    .onChange(of: status) { _, now in if now.count > 60 { status = String(now.prefix(60)) } }
                    .onSubmit { Task { await saveStatus() } }
                    .submitLabel(.done)
                    .accessibilityLabel("Your status")
                if status.trimmingCharacters(in: .whitespaces) != savedStatus {
                    Button { Task { await saveStatus() } } label: {
                        HStack { Text("Save status").font(AppFont.bodyBold); Spacer(); if saving { ProgressView() } }
                    }
                    .disabled(saving)
                }
            } header: {
                Text("Your status").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                Text("Everyone who sees you online sees it. Up to 60 characters.").font(AppFont.body)
            }
            if let rows {
                let visible = rows.filter { session.showsOnline($0.caller) }
                let on = visible.filter { $0.presence.isOnline }
                    .sorted { $0.caller.handle.localizedCompare($1.caller.handle) == .orderedAscending }
                let recent = visible.filter { $0.presence.isRecent }
                    .sorted { ($0.presence.lastSeen ?? .distantPast) > ($1.presence.lastSeen ?? .distantPast) }
                Section {
                    if on.isEmpty { EmptyLine("Nobody else is on right now.", icon: "person.wave.2") }
                    ForEach(on) { row in callerRow(row, seen: nil) }
                } header: { header("On now") } footer: {
                    Text("Rep Crew Accountability open in the last 5 minutes.").font(AppFont.body)
                }
                Section {
                    if recent.isEmpty { EmptyLine("Nobody in the last hour.", icon: "clock") }
                    ForEach(recent) { row in callerRow(row, seen: row.presence.lastSeen) }
                } header: { header("Recently") } footer: {
                    Text("On in the last hour.").font(AppFont.body)
                }
            } else if problem == nil {
                Section { ProgressView() }
            }
            if let problem { Section { Text(problem).font(AppFont.body).foregroundStyle(.red) } }
        }
        .refreshable { await load() }
        .task { await load() }
    }

    private func header(_ text: String) -> some View {
        Text(text).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
    }

    private func callerRow(_ row: CallerPresence, seen: Date?) -> some View {
        NavigationLink { UserCard(caller: row.caller) } label: {
            HStack(spacing: 12) {
            CallerAvatar(key: row.caller.id)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(row.caller.id == session.myKey ? "\(row.caller.handle) (you)" : row.caller.handle)
                        .font(AppFont.bodyBold)
                    if row.caller.incognito { Text("incognito").font(AppFont.body).foregroundStyle(.secondary) }
                    Spacer()
                    if let seen {
                        Text("seen \(seen.formatted(.relative(presentation: .named)))").font(AppFont.body).foregroundStyle(.secondary)
                    }
                }
                if !row.presence.status.isEmpty {
                    Text(row.presence.status).font(AppFont.body).foregroundStyle(.secondary)
                }
            }
            }
        }
    }

    private func load() async {
        session.touchPresence()
        do {
            rows = try await loadPresence(session); problem = nil
            if let mine = rows?.first(where: { $0.caller.id == session.myKey })?.presence.status, savedStatus.isEmpty, status.isEmpty {
                status = mine; savedStatus = mine
            }
        } catch { problem = Board.explain(error) }
    }

    private func saveStatus() async {
        guard let key = session.myKey else { return }
        let text = status.trimmingCharacters(in: .whitespaces)
        saving = true
        do {
            try await Board.saveStatus(text, myKey: key)
            savedStatus = text; status = text
            await load()
        } catch { problem = Board.explain(error) }
        saving = false
    }
}
