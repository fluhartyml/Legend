//
//  LegendProfile.swift
//  Legend
//
//  Amber A-251: a separate phone field, and Sysop-only sealed fields — kept in Rep Crew's container as Legend's own
//  record type, LegendProfile, so nothing is built twice.
//
//  REM: HIS RULING 2026-11-09 ~14:3x: "yes make legendprofile in rep crews container because you and i will be the only
//  REM: ones to use legend app in rep crew configuration it will be back in the rep crew app before smitty even sees it."
//  REM: And earlier the same day: new schema goes in Rep Crew's container, never sandbox.playground ("i dont want to have
//  REM: to make them in icloud sandbox and then have to make them in icloud repcrew all over again").
//  REM: Not Rep Crew's own Profile: written there, Legend's users would join Rep Crew's member list and Rep Crew's coaches,
//  REM: not Legend's Sysop, could unlock them. LegendProfile merges into Profile at the move back.
//
//  HOW THE SEAL WORKS (ported from Rep Crew's ContactSeal.swift):
//    Each device keeps one Curve25519 key in iCloud Keychain (it follows the person to a new device). A Sysop-only phone
//    leaves the record's plain `phone` field and goes into `sealed`: one envelope per reader — a fresh key agreement
//    with the reader's public key → HKDF-SHA256 → ChaChaPoly over the JSON. Readers: the owner, the Sysop, every coach.
//    The Sysop's public key is the LegendKey record (`legendkey.<Rep Crew ID>`) whose CloudKit CREATOR is the developer
//    account — the Sysop is him, and CloudKit (not the record's own words) says who wrote it, so it can't be faked.
//    (Developer user record in Rep Crew's container, Development: _9c345d5e0487de171f04792dc4b88366, read 2026-11-09 with
//    the server key, users/current.)
//  REM: BLUEPRINT 7.2 / CHECKLIST #41 (Rep Crew 0154be9, 689c875), his yes 2026-11-27 17:3x: "yes build all seven in legend".
//  REM: Rep Crew's rule, his words 2026-10-23: "every textbox has a privacy toggle but the coache or coaches can overide the
//  REM: toggle and see". So every coach is a reader too: each coach's LegendKey counts only when CloudKit says that coach
//  REM: wrote it and the System record still lists them as a coach. A hidden email (Show my email off) is sealed the same way.
//  REM: Like Rep Crew, a profile re-seals when the readers change, so a new coach can read it once its owner opens Settings,
//  REM: and a removed coach gets no new copies. FaceTime has no hidden value in Legend (listing is opt-in), so nothing to seal.
//
//  RECORDS (Rep Crew's container, public database) — made in Development by the first Debug save; Deploy Schema
//  Changes is his click before TestFlight builds can use them:
//    LegendProfile  `legendprofile.<Legend user key>`: phone (STRING), sealed (BYTES), owner (STRING, Rep Crew ID), updatedAt
//                   (named by the Legend key so a user page finds it directly — no query, so no index to deploy)
//    LegendKey      `legendkey.<Rep Crew ID>`: publicKey (BYTES)
//
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

#if !os(tvOS)
import CloudKit
import CryptoKit
import Foundation
import Security
import SwiftUI

enum LegendSeal {
    static let developerID = "_9c345d5e0487de171f04792dc4b88366"
    private static var container: CKContainer { CKContainer(identifier: SharedChallenges.containerID) }
    static var database: CKDatabase { container.publicCloudDatabase }

    /// This device's identity in Rep Crew's container.
    static func myID() async -> String? { try? await container.userRecordID().recordName }

    // MARK: The key, in iCloud Keychain

    private static var keyQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.legend.contactKey",
         kSecAttrAccount as String: "contactKey",
         kSecAttrSynchronizable as String: kCFBooleanTrue as Any,
         // The Mac's iCloud Keychain items live in the data protection keychain (same as iPhone and iPad).
         kSecUseDataProtectionKeychain as String: kCFBooleanTrue as Any]
    }

    static func myKey() -> Curve25519.KeyAgreement.PrivateKey? {
        var read = keyQuery
        read[kSecReturnData as String] = true
        var item: CFTypeRef?
        if SecItemCopyMatching(read as CFDictionary, &item) == errSecSuccess, let data = item as? Data {
            return try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: data)
        }
        let key = Curve25519.KeyAgreement.PrivateKey()
        var add = keyQuery
        add[kSecValueData as String] = key.rawRepresentation
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else { return nil }
        return key
    }

    // MARK: Envelopes

    private struct Envelope: Codable { let to: String; let eph: Data; let box: Data }

    static func seal<T: Encodable>(_ value: T, to readers: [String: Data]) -> Data? {
        guard let plain = try? JSONEncoder().encode(value) else { return nil }
        var out: [Envelope] = []
        for (id, raw) in readers {
            guard let pub = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: raw) else { continue }
            let eph = Curve25519.KeyAgreement.PrivateKey()
            guard let secret = try? eph.sharedSecretFromKeyAgreement(with: pub) else { continue }
            let key = secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: eph.publicKey.rawRepresentation,
                                                     sharedInfo: Data("LegendProfile".utf8), outputByteCount: 32)
            guard let box = try? ChaChaPoly.seal(plain, using: key).combined else { continue }
            out.append(Envelope(to: id, eph: eph.publicKey.rawRepresentation, box: box))
        }
        return out.isEmpty ? nil : try? JSONEncoder().encode(out)
    }

    static func open<T: Decodable>(_ type: T.Type, _ sealed: Data, as id: String) -> T? {
        guard let key = myKey() else { return nil }
        return open(type, sealed, as: id, with: key)
    }

    /// The same, with the reader's key given (this is what the device's own key goes through).
    static func open<T: Decodable>(_ type: T.Type, _ sealed: Data, as id: String, with key: Curve25519.KeyAgreement.PrivateKey) -> T? {
        guard let envelopes = try? JSONDecoder().decode([Envelope].self, from: sealed),
              let mine = envelopes.first(where: { $0.to == id }),
              let eph = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: mine.eph),
              let secret = try? key.sharedSecretFromKeyAgreement(with: eph) else { return nil }
        let symmetric = secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: mine.eph,
                                                       sharedInfo: Data("LegendProfile".utf8), outputByteCount: 32)
        guard let box = try? ChaChaPoly.SealedBox(combined: mine.box), let plain = try? ChaChaPoly.open(box, using: symmetric) else { return nil }
        return try? JSONDecoder().decode(type, from: plain)
    }

    // MARK: Keys on CloudKit

    /// Publishes this device's public key, so a profile can be sealed to it (only the developer's is trusted as Sysop).
    static func publishMyKey() async {
        guard let id = await myID(), let key = myKey() else { return }
        let recordID = CKRecord.ID(recordName: "legendkey.\(id)")
        let record = (try? await database.record(for: recordID)) ?? CKRecord(recordType: "LegendKey", recordID: recordID)
        guard (record["publicKey"] as? Data) != key.publicKey.rawRepresentation else { return }
        record["publicKey"] = key.publicKey.rawRepresentation
        _ = try? await database.save(record)
    }

    /// Who a profile is sealed to: its owner, the Sysop's key — only if CloudKit says the developer wrote it — and each
    /// coach's key, only if CloudKit says that coach wrote it (checklist #41). `coaches` = the System record's coSysops.
    static func readers(ownerID: String, coaches: [String] = []) async -> [String: Data] {
        var readers: [String: Data] = [:]
        if let key = myKey() { readers[ownerID] = key.publicKey.rawRepresentation }
        for reader in [developerID] + coaches where readers[reader] == nil {
            guard let record = try? await database.record(for: CKRecord.ID(recordName: "legendkey.\(reader)")),
                  wrote(record, reader, ownerID: ownerID), let raw = record["publicKey"] as? Data else { continue }
            readers[reader] = raw
        }
        return readers
    }

    /// CloudKit's creator is the reader (CKCurrentUserDefaultName when the reader is this device's owner).
    private static func wrote(_ record: CKRecord, _ reader: String, ownerID: String) -> Bool {
        let creator = record.creatorUserRecordID?.recordName
        return creator == reader || (creator == CKCurrentUserDefaultName && ownerID == reader)
    }

    // MARK: The real name (Amber 03.008)

    /// Keeps the whole real name sealed to the owner, the head coach and each coach, next to the phone and email in the same
    /// LegendProfile record. Writes only when the name or the readers changed. False when it could not be sealed or saved;
    /// a sealed copy this device cannot open is never overwritten (that would lose the phone and email in it).
    static func ensureRealName(_ name: String, legendKey: String, coaches: [String]) async -> Bool {
        await publishMyKey()
        guard let id = await myID() else { return false }
        let recordID = CKRecord.ID(recordName: "legendprofile.\(legendKey)")
        let record = (try? await database.record(for: recordID)) ?? CKRecord(recordType: "LegendProfile", recordID: recordID)
        var hidden = LegendPrivate(phone: nil)
        let existing = record["sealed"] as? Data
        if let existing {
            guard let opened = open(LegendPrivate.self, existing, as: id) else { return false }
            hidden = opened
        }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if existing == nil, clean.isEmpty { return true }
        hidden.realName = clean.isEmpty ? nil : clean
        let readers = await readers(ownerID: id, coaches: coaches)
        if let existing, open(LegendPrivate.self, existing, as: id)?.realName == hidden.realName,
           recipients(existing) == Set(readers.keys) { return true }
        record["owner"] = id
        record["updatedAt"] = Date.now
        if hidden.isEmpty {
            record["sealed"] = nil
        } else {
            guard let sealed = seal(hidden, to: readers) else { return false }
            record["sealed"] = sealed
        }
        do { _ = try await database.save(record); return true } catch { return false }
    }

    /// The real names this device may open from the sealed copies: its own, and everyone's when it belongs to a coach.
    static func openRealNames(ids: [String]) async -> [String: String] {
        guard let me = await myID(), !ids.isEmpty else { return [:] }
        var out: [String: String] = [:]
        for chunk in stride(from: 0, to: ids.count, by: 100).map({ Array(ids[$0..<min($0 + 100, ids.count)]) }) {
            let recordIDs = chunk.map { CKRecord.ID(recordName: "legendprofile.\($0)") }
            let found = (try? await database.records(for: recordIDs)) ?? [:]
            for (recordID, result) in found {
                guard let record = try? result.get(), let sealed = record["sealed"] as? Data,
                      let name = open(LegendPrivate.self, sealed, as: me)?.realName, !name.isEmpty else { continue }
                out[String(recordID.recordName.dropFirst("legendprofile.".count))] = name
            }
        }
        return out
    }

    /// Who a sealed blob was sealed to, so a change in coaches can re-seal it.
    static func recipients(_ sealed: Data) -> Set<String> {
        Set((try? JSONDecoder().decode([Envelope].self, from: sealed))?.map(\.to) ?? [])
    }
}

/// The fields only the owner and the coaches can read. Nil = not hidden.
struct LegendPrivate: Codable, Equatable {
    var phone: String?
    /// Checklist #41: the email, when Show my email is off.
    var email: String? = nil
    /// Amber 03.008, Michael Dec 14: "Its a security patch." The whole real name, sealed to the owner, the head coach and each
    /// coach. The plain realName on the Caller record is only the share field (filled while Show my real name is on).
    var realName: String? = nil
    var isEmpty: Bool { phone == nil && email == nil && realName == nil }
}

/// Settings → Phone: the number, and Coaches only (on by default). Also seals a hidden email for the coaches (#41).
struct LegendPhoneSection: View {
    let legendKey: String
    /// The System record's coaches (coSysops), who can read the hidden fields.
    var coaches: [String] = []
    /// Your email when Show my email is off, so the coaches can still read it. Nil = shown on your page, or none.
    var hiddenEmail: String? = nil
    /// Your real name, sealed with the rest so saving the phone never drops it (Amber 03.008).
    var hiddenRealName: String? = nil
    @AppStorage("legendPhoneSysopOnly") private var sysopOnly = true
    @State private var phone = ""
    @State private var saved = ""
    /// Checklist #45: your preferred way to be reached ("" = none). Plain; the address keeps its own lock.
    @State private var preferred = ""
    @State private var status: String?
    @State private var working = false
    @State private var loaded = false

    var body: some View {
        Section {
            TextField("Phone number", text: $phone)
                .font(AppFont.body)
                .textContentType(.telephoneNumber)
                #if os(iOS)
                .keyboardType(.phonePad)
                #endif
                .accessibilityLabel("Your phone number")
                .accessibilityIdentifier("legendPhone")
            Toggle(isOn: Binding(get: { sysopOnly }, set: { sysopOnly = $0; Task { await save() } })) {
                Text("Coaches only").font(AppFont.body)
            }
            .accessibilityIdentifier("legendPhoneSysopOnly")
            // REM: checklist #45 (Rep Crew CrewDirectory.swift ContactMethod), his "yes build both in legend" 2026-11-27:
            // REM: your choice shows as one button on your Crew List card and your page (PreferredContact.swift).
            Picker(selection: Binding(get: { preferred }, set: { preferred = $0; Task { await save() } })) {
                Text("None").font(AppFont.body).tag("")
                ForEach(ContactMethod.allCases) { Text($0.title).font(AppFont.body).tag($0.rawValue) }
            } label: { Text("Preferred way to reach you").font(AppFont.body) }
            .disabled(!loaded)
            .accessibilityIdentifier("legendPreferredContact")
            if phone.trimmingCharacters(in: .whitespaces) != saved {
                Button("Save Phone") { Task { await save() } }.font(AppFont.bodyBold).disabled(working)
                    .accessibilityIdentifier("legendPhoneSave")
            }
            if let status { Text(status).font(AppFont.body).foregroundStyle(.secondary) }
        } header: {
            Text("Phone").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            Text((sysopOnly ? "Locked so only you and the coaches can read it." : "Any crew member can see it on your page.")
                 + " Your preferred way shows as a button on your Crew List card, for anyone who can read that address.").font(AppFont.body)
        }
        .task { await load() }
        // A change in coaches or in Show my email re-seals (Rep Crew's coachKeysSignature, ContactSeal.swift).
        .onChange(of: "\(coaches.sorted())|\(hiddenEmail ?? "")|\(hiddenRealName ?? "")") { _, _ in if loaded { Task { await save(quiet: true) } } }
    }

    private func load() async {
        await LegendSeal.publishMyKey()
        guard let id = await LegendSeal.myID() else { return }
        let record = try? await LegendSeal.database.record(for: CKRecord.ID(recordName: "legendprofile.\(legendKey)"))
        var opened: LegendPrivate?
        if let sealed = record?["sealed"] as? Data { opened = LegendSeal.open(LegendPrivate.self, sealed, as: id) }
        if let plain = record?["phone"] as? String { phone = plain } else { phone = opened?.phone ?? "" }
        saved = phone
        preferred = record?["preferred"] as? String ?? ""
        loaded = true
        // Re-seal when the readers or the hidden email changed since the last save.
        let wanted = await LegendSeal.readers(ownerID: id, coaches: coaches)
        let sealedTo = (record?["sealed"] as? Data).map(LegendSeal.recipients) ?? []
        let hidden = privateFields(phone.trimmingCharacters(in: .whitespaces))
        if hidden.isEmpty ? record?["sealed"] != nil : (sealedTo != Set(wanted.keys) || opened != hidden) {
            await save(quiet: true)
        }
    }

    private func privateFields(_ text: String) -> LegendPrivate {
        LegendPrivate(phone: sysopOnly && !text.isEmpty ? text : nil, email: hiddenEmail,
                      realName: (hiddenRealName ?? "").isEmpty ? nil : hiddenRealName)
    }

    private func save(quiet: Bool = false) async {
        working = true
        defer { working = false }
        guard let id = await LegendSeal.myID() else { status = "Sign in to iCloud to save your phone number."; return }
        let text = phone.trimmingCharacters(in: .whitespaces)
        let recordID = CKRecord.ID(recordName: "legendprofile.\(legendKey)")
        let record = (try? await LegendSeal.database.record(for: recordID)) ?? CKRecord(recordType: "LegendProfile", recordID: recordID)
        record["owner"] = id
        record["updatedAt"] = Date.now
        record["phone"] = !sysopOnly && !text.isEmpty ? text : nil
        record["preferred"] = preferred.isEmpty ? nil : preferred
        let hidden = privateFields(text)
        if hidden.isEmpty {
            record["sealed"] = nil
        } else {
            guard let sealed = LegendSeal.seal(hidden, to: await LegendSeal.readers(ownerID: id, coaches: coaches)) else {
                status = "Couldn't lock it on this device, so it wasn't saved."; return
            }
            record["sealed"] = sealed
        }
        do {
            _ = try await LegendSeal.database.save(record)
            saved = text
            if !quiet { status = text.isEmpty && saved.isEmpty && preferred.isEmpty ? "Phone number removed." : "Saved." }
        } catch {
            status = "Couldn't save it: \(error.localizedDescription)"
        }
    }
}

/// A user's page: their phone — plain if they share it, unlocked if this device is a reader (them, the Sysop, a coach) —
/// and their hidden email, for readers only (#41).
struct LegendPhoneRow: View {
    let legendKey: String
    @State private var phone: String?
    @State private var email: String?

    var body: some View {
        Group {
            if let phone {
                LabeledContent { Text(phone).font(AppFont.body).textSelection(.enabled) } label: { Text("Phone").font(AppFont.body) }
                    .accessibilityIdentifier("userPhone")
            }
            if let email {
                LabeledContent { Text(email).font(AppFont.body).textSelection(.enabled) } label: { Text("Email, coaches only").font(AppFont.body) }
                    .accessibilityIdentifier("userSealedEmail")
            }
        }
        .task {
            guard let record = try? await LegendSeal.database.record(for: CKRecord.ID(recordName: "legendprofile.\(legendKey)")) else { return }
            if let plain = record["phone"] as? String { phone = plain }
            guard let sealed = record["sealed"] as? Data, let me = await LegendSeal.myID(),
                  let p = LegendSeal.open(LegendPrivate.self, sealed, as: me) else { return }
            if phone == nil { phone = p.phone }
            email = p.email
        }
    }
}
#endif
