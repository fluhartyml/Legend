//
//  EmailBlacklist.swift
//  Legend
//
//  Previously verified emails, and the head coach's blacklist. Sysop Menu → Email Blacklist.
//  REM: HIS MEMORY OF THE BBS, 2026-11-14: "the call back verification door would keep track of phone numbers verified in
//  REM: the bast so they couldnt use the phone number again, that list would sometimes be used as a blacklist where
//  REM: sysops would put bad users phone numbers and kick ban them from the board so they couldnt make a new user account."
//  REM: HIS DESIGN, same day: "keep a list of previously verified emails so one email can only be used onve and have a
//  REM: sysop menu link where the head coach or coaches depending on the head coach's toggled permissions ... place or
//  REM: remove an email address ... to blacklist or un-blacklist" · appeals: "the coaches or head coach needs to be able
//  REM: to type in the email address from the appealant or the email address of the bad hombre ... without looking up in
//  REM: the database" · "the head coach may need to lok up by user name if an appeal goes through". Then "code it".
//  REM: HOW:
//  REM: · One address, one account: the verification server (repcrew-email-worker) refuses an address another member
//  REM:   already verified. That is the server half.
//  REM: · Addresses are never stored, only their fingerprint (sha256, EmailVerification.hash), so nobody can read a
//  REM:   member's email from the board — a coach types the address they already have and the app compares fingerprints.
//  REM: · "emailowner" (SysopMail): each verified member's own app records the fingerprint of their verified address, so a
//  REM:   blacklist entry knows which member it belonged to and the head coach can find it by crew member name.
//  REM: · "emailblock" (SysopMail): fingerprint, member key (may be empty), on/off. It counts only if the head coach wrote
//  REM:   it, or a coach while Security Levels lets coaches use Email Blacklist — checked from WHO wrote it (CloudKit's
//  REM:   creator), like takedowns. A blacklisted address doesn't count as verified, and the app won't send it a link.
//  REM: · Claude's call: blacklisting an address doesn't ban the member; the Crew Member Editor still does that.

import CryptoKit
import SwiftUI

enum EmailBlacklist {
    static let kinds = ["emailowner", "emailblock"]

    struct Entry: Identifiable {
        let hash: String
        let member: String?
        let by: String
        let on: Date?
        var id: String { hash }
    }

    struct State {
        /// Fingerprint → the member whose verified email it is.
        var owners: [String: String] = [:]
        /// Fingerprints blacklisted now (the latest trusted on/off for each).
        var blocked: [String: Entry] = [:]
    }

    private static func lines(_ text: String) -> [String] { text.components(separatedBy: "\n") }

    /// Same fingerprint as the verification server: sha256 of the trimmed, lowercased address.
    static func hash(_ email: String) -> String {
        let normalized = email.trimmingCharacters(in: .whitespaces).lowercased()
        return SHA256.hash(data: Data(normalized.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// May this person's blacklist records count? The head coach, or a coach while Security Levels allows it.
    static func trusted(_ key: String, info: SystemInfo) -> Bool {
        key == info.sysop || (info.coSysops.contains(key)
            && info.table.access(.emailBlacklist).allows(level: Earned.coSysop, flags: []))
    }

    static func load(info: SystemInfo, myKey: String) async -> State {
        guard let mail = try? await Board.groupMail(myKey: myKey, kinds: kinds) else { return State() }
        var state = State()
        // Only a member's own record says which email is theirs.
        for record in mail where record.kind == "emailowner" && record.id == "emailowner-\(record.fromKey)" && !record.text.isEmpty {
            state.owners[record.text] = record.fromKey
        }
        let blocks = mail.filter { $0.kind == "emailblock" && trusted($0.fromKey, info: info) }
            .sorted { ($0.sent ?? .distantPast) < ($1.sent ?? .distantPast) }
        for record in blocks {
            let parts = lines(record.text)
            guard parts.count >= 3, !parts[0].isEmpty else { continue }
            if parts[2] == "on" {
                state.blocked[parts[0]] = Entry(hash: parts[0], member: parts[1].isEmpty ? state.owners[parts[0]] : parts[1],
                                                by: record.fromKey, on: record.sent)
            } else {
                state.blocked[parts[0]] = nil
            }
        }
        return state
    }

    static func isBlocked(hash: String, info: SystemInfo, myKey: String) async -> Bool {
        await load(info: info, myKey: myKey).blocked[hash] != nil
    }

    #if !os(tvOS)
    /// At each refresh, once your email is verified: record its fingerprint as yours, and say if it's blacklisted.
    /// Returns false when it's blacklisted (then it doesn't count as verified).
    static func checkIn(info: SystemInfo, myKey: String, handle: String) async -> Bool {
        guard let crewKey = await SharedChallenges.crewKey(),
              let address = UserDefaults.standard.string(forKey: EmailVerification.verifiedAddressKey(crewKey)) else { return true }
        let hash = EmailBlacklist.hash(address)
        let state = await load(info: info, myKey: myKey)
        if state.owners[hash] != myKey {
            try? await Board.saveGroupMail("emailowner-\(myKey)", kind: "emailowner", text: hash, handle: handle)
        }
        return state.blocked[hash] == nil
    }
    #endif

    static func set(hash: String, member: String?, on: Bool, handle: String) async throws {
        try await Board.saveGroupMail("emailblock-\(hash.prefix(16))-\(UUID().uuidString)", kind: "emailblock",
                                      text: [hash, member ?? "", on ? "on" : "off"].joined(separator: "\n"), handle: handle)
    }
}

// MARK: - Sysop Menu → Email Blacklist

struct EmailBlacklistScreen: View {
    @EnvironmentObject private var session: Session
    @State private var state = EmailBlacklist.State()
    @State private var roster: BoardRoster?
    @State private var address = ""
    @State private var search = ""
    @State private var working = false
    @State private var note: String?

    private var typedHash: String? {
        let a = address.trimmingCharacters(in: .whitespaces)
        return a.contains("@") ? EmailBlacklist.hash(a) : nil
    }

    private func handle(_ key: String?) -> String {
        guard let key else { return "Not a crew member" }
        return roster?.people.first { $0.id == key }?.caller.handle ?? "A crew member"
    }

    /// Members with a verified email whose name matches the search.
    private var found: [BoardRoster.Person] {
        let words = search.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty, let roster else { return [] }
        let verified = Set(state.owners.values)
        return roster.people.filter { verified.contains($0.id) && $0.caller.handle.localizedCaseInsensitiveContains(words) }
    }

    private func hash(of member: String) -> String? { state.owners.first { $0.value == member }?.key }

    var body: some View {
        MenuFrame(page: "Email Blacklist") {
            if !session.can(.emailBlacklist) {
                Section { Text("The head coach decides who can use the Email Blacklist, in Security Levels.").font(AppFont.body) }
            } else {
                Section {
                    TextField("Email address", text: $address)
                        .font(AppFont.body)
                        .textContentType(.emailAddress)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        #endif
                        .accessibilityLabel("Email address to blacklist")
                    if let hash = typedHash {
                        let blocked = state.blocked[hash] != nil
                        Text(blocked ? "Blacklisted." : state.owners[hash] != nil ? "Verified by \(handle(state.owners[hash]))." : "Not verified by anyone here.")
                            .font(AppFont.body).foregroundStyle(.secondary)
                        Button(blocked ? "Remove from Blacklist" : "Blacklist", role: blocked ? nil : .destructive) {
                            act(hash: hash, member: state.owners[hash], on: !blocked) { address = "" }
                        }
                        .font(AppFont.bodyBold).disabled(working)
                    }
                } header: { header("Type an email") } footer: {
                    Text("A blacklisted email can't be verified on any account. Each email can be verified on only one account. Addresses aren't stored, so they can't be read back here.")
                        .font(AppFont.body)
                }

                Section {
                    TextField("Crew member name", text: $search).font(AppFont.body).autocorrectionDisabled()
                    ForEach(found) { person in
                        if let hash = hash(of: person.id) {
                            let blocked = state.blocked[hash] != nil
                            Button(blocked ? "Remove \(person.caller.handle)'s email from the blacklist" : "Blacklist \(person.caller.handle)'s email",
                                   role: blocked ? nil : .destructive) {
                                act(hash: hash, member: person.id, on: !blocked) { search = "" }
                            }
                            .font(AppFont.body).disabled(working)
                        }
                    }
                } header: { header("Find by crew member name") } footer: {
                    Text("For an appeal: find the member and remove their email from the blacklist.").font(AppFont.body)
                }

                Section {
                    if state.blocked.isEmpty {
                        EmptyLine("No emails are blacklisted.", icon: "checkmark.shield")
                    }
                    ForEach(state.blocked.values.sorted { ($0.on ?? .distantPast) > ($1.on ?? .distantPast) }) { entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(handle(entry.member)).font(AppFont.body)
                                Text("Blacklisted by \(handle(entry.by))").font(AppFont.body).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Remove") { act(hash: entry.hash, member: entry.member, on: false) {} }
                                .font(AppFont.bodyBold).disabled(working)
                                .accessibilityLabel("Remove \(handle(entry.member))'s email from the blacklist")
                        }
                    }
                } header: { header("Blacklisted") }

                if let note { Section { Text(note).font(AppFont.body) } }
            }
        }
        .task { await reload() }
    }

    private func reload() async {
        guard let info = session.system, let key = session.myKey else { return }
        state = await EmailBlacklist.load(info: info, myKey: key)
        if roster == nil { roster = try? await BoardRoster.load(session) }
    }

    private func act(hash: String, member: String?, on: Bool, then: @escaping () -> Void) {
        Task {
            working = true; note = nil
            do {
                try await EmailBlacklist.set(hash: hash, member: member, on: on, handle: session.me?.handle ?? "")
                session.log(on ? "%UN blacklisted the email of \(handle(member))" : "%UN removed the email of \(handle(member)) from the blacklist")
                note = on ? "Blacklisted." : "Removed from the blacklist."
                then()
                await reload()
            } catch {
                note = Board.explain(error)
            }
            working = false
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
    }
}
