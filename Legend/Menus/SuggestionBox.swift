//
//  SuggestionBox.swift
//  Legend
//
//  The Suggestion Box: any user sends the Sysop an idea for the board. It lands in Sysop Mail, marked "Suggestion".
//  REM: his word, 2026-11-01: "suggestion boc on the main menu" · "yes build the suggestion box".

import SwiftUI

struct SuggestionBox: View {
    @EnvironmentObject private var session: Session
    @State private var text = ""
    @State private var sending = false
    @State private var sent = false
    @State private var problem: String?

    var body: some View {
        MenuFrame(page: "Suggestion Box") {
            if sent {
                Section {
                    Text("Sent. The Sysop will read it.").font(AppFont.bodyBold)
                    Button("Write another") {
                        text = ""
                        sent = false
                    }
                    .font(AppFont.bodyBold)
                }
            } else {
                // REM: same dark headings and hints as Contact the Sysop (his build 25 note: "Fonts are too light to see").
                Section {
                    TextField(text: $text, prompt: Text("Your idea for the system").foregroundStyle(.secondary),
                              axis: .vertical) { Text("Suggestion") }
                        .font(AppFont.body)
                        .lineLimit(5...12)
                } header: {
                    Text("Suggestion").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                } footer: {
                    Text("Only the Sysop reads this. It's sent with your handle.").font(AppFont.body).foregroundStyle(.primary)
                }
                Section {
                    Button {
                        Task { await send() }
                    } label: {
                        HStack {
                            Text("Send to the Sysop").font(AppFont.bodyBold)
                            Spacer()
                            if sending { ProgressView() }
                        }
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending)
                } footer: {
                    if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
                }
            }
        }
    }

    private func send() async {
        sending = true
        problem = nil
        do {
            try await Board.sendSysopMail(from: session.me?.handle ?? "", replyTo: "",
                                          text: text.trimmingCharacters(in: .whitespacesAndNewlines), suggestion: true)
            sent = true
        } catch {
            problem = Board.explain(error)
        }
        sending = false
    }
}
