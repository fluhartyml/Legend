//
//  ContactSysop.swift
//  Legend
//
//  Contact the Sysop: a letter that reaches the Sysop from anywhere, even the Shuttle or a ban.
//  REM: his word, 2026-10-30: "shuttle login needs a send an email to the sysop or a contact sysop form incase the user
//  has been banned by a co sysop or a 'team leader'". It goes to the Sysop alone; Co-Sysops never see it.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

struct ContactSysop: View {
    var handle = ""
    @Environment(\.dismiss) private var dismiss
    @State private var from = ""
    @State private var replyTo = ""
    @State private var text = ""
    @State private var sending = false
    @State private var sent = false
    @State private var problem: String?
    @ObservedObject private var system = SystemName.shared

    var body: some View {
        NavigationStack {
            MenuFrame(page: "Contact the Head Coach") {
                if sent {
                    Section {
                        Text(system.sysopName.isEmpty ? "Sent. The head coach will read it." : "Sent. \(system.sysopName) will read it.").font(AppFont.bodyBold)
                        Button("Done") { dismiss() }.font(AppFont.bodyBold)
                    }
                } else {
                    // REM: his TestFlight note, build 25 (2026-11-01 01:07): "Fonts are too light to see and handle user
                    // name should be a separate line from email address". Each box gets its own section with a dark
                    // heading, the hint inside is darker than the system's pale placeholder, and the footer is dark too.
                    Section {
                        TextField(text: $from, prompt: hint("Crew member name")) { Text("Crew member name") }
                            .font(AppFont.body)
                    } header: {
                        label("Crew member name")
                    }
                    Section {
                        TextField(text: $replyTo, prompt: hint("you@example.com")) { Text("Email") }
                            .font(AppFont.body)
                            .phoneKeyboard(.emailAddress)
                            .textContentType(.emailAddress)
                            .capitalizeOnPhone(.never)
                            .autocorrectionDisabled()
                    } header: {
                        label("Email for a reply (optional)")
                    }
                    Section {
                        TextField(text: $text, prompt: hint("Write to the head coach"), axis: .vertical) { Text("Message") }
                            .font(AppFont.body)
                            .lineLimit(5...12)
                    } header: {
                        label("Message")
                    } footer: {
                        Text(system.sysopName.isEmpty ? "Only the head coach reads this." : "Only \(system.sysopName), the head coach, reads this.").font(AppFont.body).foregroundStyle(.primary)
                    }
                    Section {
                        Button {
                            Task { await send() }
                        } label: {
                            HStack {
                                Text("Send to the Head Coach").font(AppFont.bodyBold)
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
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.font(AppFont.body)
                }
            }
        }
        // REM: on the Mac a sheet sizes to its content, and a List has none of its own, so the
        // sheet came up empty with only Cancel (his screen, build 24, 2026-10-31). Give it room.
        #if os(macOS)
        .frame(minWidth: 520, idealWidth: 560, minHeight: 560, idealHeight: 620)
        #endif
        .onAppear { if from.isEmpty { from = handle } }
    }

    /// A section heading in full-strength text, not the system's gray.
    private func label(_ words: String) -> some View {
        Text(words).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
    }

    /// Hint text inside an empty box: darker than the default placeholder so it can be read.
    private func hint(_ words: String) -> Text {
        Text(words).foregroundStyle(.secondary)
    }

    private func send() async {
        sending = true
        problem = nil
        do {
            try await Board.sendSysopMail(from: from.trimmingCharacters(in: .whitespaces),
                                          replyTo: replyTo.trimmingCharacters(in: .whitespaces),
                                          text: text.trimmingCharacters(in: .whitespacesAndNewlines))
            sent = true
        } catch {
            problem = Board.explain(error)
        }
        sending = false
    }
}

/// What a banned caller sees instead of the board.
struct BannedScreen: View {
    @EnvironmentObject private var session: Session
    let bans: [Ban]
    @ObservedObject private var systemName = SystemName.shared
    @State private var contacting = false

    var body: some View {
        MenuFrame(page: "Access Denied") {
            Section {
                Text("You've been banned from \(systemName.name).").font(AppFont.bodyBold)
                ForEach(bans) { ban in
                    if !ban.reason.isEmpty {
                        Text("Reason: \(ban.reason)").font(AppFont.body)
                    }
                }
            }
            Section {
                Button { contacting = true } label: {
                    MenuRow(title: "Contact the Head Coach", icon: "envelope.fill")
                }
                Button { session.logoff() } label: {
                    MenuRow(title: "Sign Out", icon: "rectangle.portrait.and.arrow.right")
                }
            } footer: {
                Text("The head coach can lift any ban.").font(AppFont.body)
            }
        }
        .sheet(isPresented: $contacting) { ContactSysop(handle: session.me?.handle ?? "") }
    }
}
