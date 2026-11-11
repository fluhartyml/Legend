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
//    with the reader's public key → HKDF-SHA256 → ChaChaPoly over the JSON. Readers: the owner, and the Sysop.
//    The Sysop's public key is the LegendKey record (`legendkey.<Rep Crew ID>`) whose CloudKit CREATOR is the developer
//    account — the Sysop is him, and CloudKit (not the record's own words) says who wrote it, so it can't be faked.
//    (Developer user record in Rep Crew's container, Development: _9c345d5e0487de171f04792dc4b88366, read 2026-11-09 with
//    the server key, users/current.) Co-Sysops as readers come later.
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
        guard let key = myKey(), let envelopes = try? JSONDecoder().decode([Envelope].self, from: sealed),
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

    /// Who a profile is sealed to: its owner, and the Sysop's key — only if CloudKit says the developer wrote it.
    static func readers(ownerID: String) async -> [String: Data] {
        var readers: [String: Data] = [:]
        if let key = myKey() { readers[ownerID] = key.publicKey.rawRepresentation }
        if let sysop = try? await database.record(for: CKRecord.ID(recordName: "legendkey.\(developerID)")),
           sysop.creatorUserRecordID?.recordName == developerID || (sysop.creatorUserRecordID?.recordName == CKCurrentUserDefaultName && ownerID == developerID),
           let raw = sysop["publicKey"] as? Data {
            readers[developerID] = raw
        }
        return readers
    }
}

struct LegendPrivate: Codable { var phone: String? }

/// Settings → Phone: the number, and Sysop only (on by default).
struct LegendPhoneSection: View {
    let legendKey: String
    @AppStorage("legendPhoneSysopOnly") private var sysopOnly = true
    @State private var phone = ""
    @State private var saved = ""
    @State private var status: String?
    @State private var working = false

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
                Text("Head coach only").font(AppFont.body)
            }
            .accessibilityIdentifier("legendPhoneSysopOnly")
            if phone.trimmingCharacters(in: .whitespaces) != saved {
                Button("Save Phone") { Task { await save() } }.font(AppFont.bodyBold).disabled(working)
                    .accessibilityIdentifier("legendPhoneSave")
            }
            if let status { Text(status).font(AppFont.body).foregroundStyle(.secondary) }
        } header: {
            Text("Phone").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            Text(sysopOnly ? "Locked so only you and the head coach can read it." : "Any crew member can see it on your page.").font(AppFont.body)
        }
        .task { await load() }
    }

    private func load() async {
        await LegendSeal.publishMyKey()
        guard let id = await LegendSeal.myID(),
              let record = try? await LegendSeal.database.record(for: CKRecord.ID(recordName: "legendprofile.\(legendKey)")) else { return }
        if let plain = record["phone"] as? String { phone = plain }
        else if let sealed = record["sealed"] as? Data, let p = LegendSeal.open(LegendPrivate.self, sealed, as: id) { phone = p.phone ?? "" }
        saved = phone
    }

    private func save() async {
        working = true
        defer { working = false }
        guard let id = await LegendSeal.myID() else { status = "Sign in to iCloud to save your phone number."; return }
        let text = phone.trimmingCharacters(in: .whitespaces)
        let recordID = CKRecord.ID(recordName: "legendprofile.\(legendKey)")
        let record = (try? await LegendSeal.database.record(for: recordID)) ?? CKRecord(recordType: "LegendProfile", recordID: recordID)
        record["owner"] = id
        record["updatedAt"] = Date.now
        if text.isEmpty {
            record["phone"] = nil; record["sealed"] = nil
        } else if sysopOnly {
            guard let sealed = LegendSeal.seal(LegendPrivate(phone: text), to: await LegendSeal.readers(ownerID: id)) else {
                status = "Couldn't lock the number on this device, so it wasn't saved."; return
            }
            record["phone"] = nil; record["sealed"] = sealed
        } else {
            record["phone"] = text; record["sealed"] = nil
        }
        do {
            _ = try await LegendSeal.database.save(record)
            saved = text
            status = text.isEmpty ? "Phone number removed." : "Saved."
        } catch {
            status = "Couldn't save it: \(error.localizedDescription)"
        }
    }
}

/// A user's page: their phone — plain if they share it, unlocked if this device is a reader (them, or the Sysop).
struct LegendPhoneRow: View {
    let legendKey: String
    @State private var phone: String?

    var body: some View {
        Group {
            if let phone {
                LabeledContent { Text(phone).font(AppFont.body).textSelection(.enabled) } label: { Text("Phone").font(AppFont.body) }
                    .accessibilityIdentifier("userPhone")
            }
        }
        .task {
            guard let record = try? await LegendSeal.database.record(for: CKRecord.ID(recordName: "legendprofile.\(legendKey)")) else { return }
            if let plain = record["phone"] as? String { phone = plain; return }
            guard let sealed = record["sealed"] as? Data, let me = await LegendSeal.myID(),
                  let p = LegendSeal.open(LegendPrivate.self, sealed, as: me == LegendSeal.developerID ? LegendSeal.developerID : me) else { return }
            phone = p.phone
        }
    }
}
#endif
