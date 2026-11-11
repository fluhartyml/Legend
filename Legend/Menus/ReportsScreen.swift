//
//  ReportsScreen.swift
//  Legend
//
//  Reports: every user report, newest first, each with a way into the User Editor. The Sysop's alone.
//  REM: his word, 2026-10-31: "add report and block for users". Reports reach the Sysop only, like Sysop Mail, so a
//  Co-Sysop who is reported can't stand in the way (Claude's call, same reasoning as his Contact the Sysop rule).
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

struct ReportsScreen: View {
    @EnvironmentObject private var session: Session
    @State private var reports: [Board.Report] = []
    @State private var loading = true
    @State private var problem: String?
    /// REM: his feedback, build 56 (2026-11-02): Reports "could also show the sysop logs". Reports | Sysop Log.
    @State private var showLog = false
    @State private var log: [Board.LogLine]?
    @State private var logDays = 1
    /// Live: refresh every 5 seconds, the FOSSIL-era sysop looking over the caller's shoulder.
    @State private var watching = false

    var body: some View {
        MenuFrame(page: showLog ? "Head Coach Log" : "Reports") {
            if session.isSysop {
                Section {
                    Picker("Show", selection: $showLog) {
                        Text("Reports").tag(false)
                        Text("Head Coach Log").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                }
            }
            if !session.isSysop {
                Section { Text("Only the head coach reads reports.").font(AppFont.body) }
            } else if showLog {
                Section {
                    Picker("Since", selection: $logDays) {
                        Text("Today").tag(1)
                        Text("7 days").tag(7)
                        Text("30 days").tag(30)
                    }
                    .font(AppFont.body)
                    Toggle(isOn: $watching) { Text("Watch live").font(AppFont.body) }
                    if let log {
                        if log.isEmpty { EmptyLine("Nothing logged.", icon: "list.bullet.rectangle") }
                        ForEach(log) { line in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(line.line).font(AppFont.body).monospaced()
                                Text(line.posted.formatted(date: .abbreviated, time: .standard)).font(AppFont.body).foregroundStyle(.secondary)
                            }
                        }
                    } else {
                        ProgressView()
                    }
                } footer: {
                    Text("Every crew member's logons, logoffs, the pages they open, what they post, note, one-line and say in chat, reports, blocks, surveys and moderator actions, newest first. Watch live refreshes every 5 seconds.")
                        .font(AppFont.body)
                }
                .task(id: "\(logDays)-\(watching)") {
                    await loadLog()
                    while watching && !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(5))
                        if let key = session.myKey,
                           let fresh = try? await Board.sysopLog(since: Date().addingTimeInterval(-Double(logDays) * 86_400), myKey: key) {
                            log = fresh
                        }
                    }
                }
            } else if loading {
                Section { ProgressView() }
            } else if reports.isEmpty && problem == nil {
                Section { EmptyLine("No reports.", icon: "flag") }
            } else {
                ForEach(reports) { report in
                    Section {
                        Text(report.reason).font(AppFont.body)
                        if !report.reported.isEmpty {
                            NavigationLink { CallerEditorLoader(key: report.reported) } label: {
                                Text("Open \(report.reportedHandle) in the Crew Member Editor").font(AppFont.bodyBold)
                            }
                        }
                    } header: {
                        Text("\(report.from.isEmpty ? "Someone" : report.from) reported \(report.reportedHandle) · \(report.sent?.formatted(date: .abbreviated, time: .shortened) ?? "")")
                            .font(AppFont.body).textCase(nil)
                    }
                }
            }
            if let problem {
                Section { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            }
        }
        .refreshable { await load() }
        .task { if loading { await load() } }
    }

    private func loadLog() async {
        guard session.isSysop, let key = session.myKey else { return }
        log = nil
        do {
            log = try await Board.sysopLog(since: Date().addingTimeInterval(-Double(logDays) * 86_400), myKey: key)
        } catch {
            problem = Board.explain(error)
            log = []
        }
    }

    private func load() async {
        guard session.isSysop else { loading = false; return }
        problem = nil
        do {
            reports = try await Board.reports()
        } catch {
            problem = Board.explain(error)
        }
        loading = false
    }
}
