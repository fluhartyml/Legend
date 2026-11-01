//
//  SysopMailScreen.swift
//  Legend
//
//  Sysop Mail: every Contact the Sysop letter and Suggestion Box idea, newest first. The Sysop's alone.
//  REM: his word, 2026-10-30: a contact form for "the user has been banned by a co sysop". Only the Sysop reads these.

import SwiftUI

struct SysopMailScreen: View {
    @EnvironmentObject private var session: Session
    @State private var mail: [Board.SysopMail] = []
    @State private var loading = true
    @State private var problem: String?

    var body: some View {
        MenuFrame(page: "Sysop Mail") {
            if !session.isSysop {
                Section { Text("Only the Sysop reads Sysop Mail.").font(AppFont.body) }
            } else if loading {
                Section { ProgressView() }
            } else if mail.isEmpty && problem == nil {
                Section { Text("No letters.").font(AppFont.body).foregroundStyle(.secondary) }
            } else {
                ForEach(mail) { letter in
                    Section {
                        Text(letter.text).font(AppFont.body)
                        if !letter.replyTo.isEmpty {
                            Text("Reply to \(letter.replyTo)").font(AppFont.body).foregroundStyle(.secondary)
                            // REM: tvOS has no text selection (no pointer, no copy), so it reads the address only.
                            #if !os(tvOS)
                                .textSelection(.enabled)
                            #endif
                        }
                    } header: {
                        // REM: Suggestion Box letters (2026-11-01) are marked so the Sysop can tell them from a plea for help.
                        Text("\(letter.isSuggestion ? "Suggestion · " : "")\(letter.from.isEmpty ? "No name" : letter.from) · \(letter.sent?.formatted(date: .abbreviated, time: .shortened) ?? "")")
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
            mail = try await Board.sysopMail()
        } catch {
            problem = Board.explain(error)
        }
        loading = false
    }
}
