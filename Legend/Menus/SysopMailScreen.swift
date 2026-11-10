//
//  SysopMailScreen.swift
//  Legend
//
//  Sysop Mail: every Contact the Sysop letter and Suggestion Box idea, newest first. The Sysop's alone.
//  REM: his word, 2026-10-30: a contact form for "the user has been banned by a co sysop". Only the Sysop reads these.
//  REM: his feedback, build 56 (2026-11-02): "The sysop messages should be displayed an organized like apple mail does
//  with emails that open and are replied to". So: an inbox (unread dot, sender, preview, date) → a reader (From, date,
//  the whole letter, Reply / Delete / Previous / Next), the same shape as his 2026-10-30 mail reader rule.
//  Read and Deleted are kept on the Sysop's device: CloudKit lets only a letter's writer delete it.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

// REM: his words, 2026-11-03: "yes build the engine with sysop mail first". Sysop Mail is now the mail engine's first
// account (Mail/MailEngine.swift): Inbox, Archive, Trash, a Suggestions smart mailbox, and the Sysop's own mailboxes.
// The old per-device Read and Deleted lists come over once (Deleted → Trash); their keys are left in place, unread.

extension MailAccount {
    /// Every Contact the Sysop letter and Suggestion Box idea. The Sysop's alone.
    static let sysop = MailAccount(
        key: "sysop",
        name: "Head Coach Mail",
        load: {
            try await Board.sysopMail().map {
                MailMessage(id: $0.id, from: $0.from, replyTo: $0.replyTo, text: $0.text, sent: $0.sent,
                            tag: $0.isSuggestion ? "Suggestion" : "Contact the Head Coach", fromKey: $0.fromKey)
            }
        },
        smart: [SmartMailbox(id: "suggestions", name: "Suggestions", icon: "lightbulb.fill") { $0.tag == "Suggestion" }],
        reply: { letter in
            var parts = URLComponents()
            parts.scheme = "mailto"
            parts.path = letter.replyTo
            parts.queryItems = [URLQueryItem(name: "subject", value: "Re: your message to \(System.name)"),
                                URLQueryItem(name: "body", value: "\n\n> " + letter.text.replacingOccurrences(of: "\n", with: "\n> "))]
            if let url = parts.url { openMailto(url) }
        }
    )

    @MainActor private static func openMailto(_ url: URL) {
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #elseif os(iOS)
        UIApplication.shared.open(url)
        #endif
    }
}

struct SysopMailScreen: View {
    @EnvironmentObject private var session: Session

    var body: some View {
        MenuFrame(page: "Head Coach Mail") {
            if !session.isSysop {
                Section { Text("Only the head coach reads Head Coach Mail.").font(AppFont.body) }
            } else {
                MailboxesSections(account: .sysop)
            }
        }
        .onAppear {
            MailboxStore.shared.adopt("sysop",
                                      read: Set(UserDefaults.standard.stringArray(forKey: "sysopMailRead") ?? []),
                                      deleted: Set(UserDefaults.standard.stringArray(forKey: "sysopMailDeleted") ?? []),
                                      flag: "sysopMailAdopted")
        }
    }
}
