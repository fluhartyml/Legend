//
//  ContactSysop.swift
//  Legend
//
//  Contact the Sysop: a letter that reaches the Sysop from anywhere, even the Shuttle or a ban.
//  REM: his word, 2026-10-30: "shuttle login needs a send an email to the sysop or a contact sysop form incase the user
//  has been banned by a co sysop or a 'team leader'". It goes to the Sysop alone; Co-Sysops never see it.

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

    var body: some View {
        NavigationStack {
            MenuFrame(page: "Contact the Sysop") {
                if sent {
                    Section {
                        Text("Sent. The Sysop will read it.").font(AppFont.bodyBold)
                        Button("Done") { dismiss() }.font(AppFont.bodyBold)
                    }
                } else {
                    Section {
                        TextField("Your handle or name", text: $from).font(AppFont.body)
                        TextField("Email for a reply (optional)", text: $replyTo)
                            .font(AppFont.body)
                            .phoneKeyboard(.emailAddress)
                            .textContentType(.emailAddress)
                            .capitalizeOnPhone(.never)
                            .autocorrectionDisabled()
                    }
                    Section {
                        TextField("Your message", text: $text, axis: .vertical)
                            .font(AppFont.body)
                            .lineLimit(5...12)
                    } footer: {
                        Text("Only the Sysop reads this.").font(AppFont.body)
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
                    MenuRow(title: "Contact the Sysop", icon: "envelope.fill")
                }
                Button { session.logoff() } label: {
                    MenuRow(title: "Logoff", icon: "rectangle.portrait.and.arrow.right")
                }
            } footer: {
                Text("The Sysop can lift any ban.").font(AppFont.body)
            }
        }
        .sheet(isPresented: $contacting) { ContactSysop(handle: session.me?.handle ?? "") }
    }
}
