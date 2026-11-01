//
//  ReportsScreen.swift
//  Legend
//
//  Reports: every user report, newest first, each with a way into the User Editor. The Sysop's alone.
//  REM: his word, 2026-10-31: "add report and block for users". Reports reach the Sysop only, like Sysop Mail, so a
//  Co-Sysop who is reported can't stand in the way (Claude's call, same reasoning as his Contact the Sysop rule).

import SwiftUI

struct ReportsScreen: View {
    @EnvironmentObject private var session: Session
    @State private var reports: [Board.Report] = []
    @State private var loading = true
    @State private var problem: String?

    var body: some View {
        MenuFrame(page: "Reports") {
            if !session.isSysop {
                Section { Text("Only the Sysop reads reports.").font(AppFont.body) }
            } else if loading {
                Section { ProgressView() }
            } else if reports.isEmpty && problem == nil {
                Section { Text("No reports.").font(AppFont.body).foregroundStyle(.secondary) }
            } else {
                ForEach(reports) { report in
                    Section {
                        Text(report.reason).font(AppFont.body)
                        if !report.reported.isEmpty {
                            NavigationLink { CallerEditorLoader(key: report.reported) } label: {
                                Text("Open \(report.reportedHandle) in the User Editor").font(AppFont.bodyBold)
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
