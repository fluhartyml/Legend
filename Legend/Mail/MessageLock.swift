//
//  MessageLock.swift
//  Legend
//
//  The lock on member messages: each person has a key pair. The private half never leaves their iCloud Keychain; the
//  public half sits on their caller record. Two people's halves make the same secret, so only they can open a message.
//
//  REM: amber 100 (his word 2026-11-08, quick messages, no length limit). Curve25519 key agreement → HKDF-SHA256 →
//  REM: AES-GCM, all Apple CryptoKit. The key syncs through iCloud Keychain so your other devices can read your messages.
//

import CryptoKit
import Foundation
import Security

enum MessageLock {
    private static let service = "com.sandbox.legendapp.messagekey"

    /// My private key, made once and kept in iCloud Keychain.
    static func myKey() throws -> Curve25519.KeyAgreement.PrivateKey {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrSynchronizable as String: true, kSecReturnData as String: true]
        var item: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data {
            return try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: data)
        }
        let key = Curve25519.KeyAgreement.PrivateKey()
        let add: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                  kSecAttrSynchronizable as String: true,
                                  kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
                                  kSecValueData as String: key.rawRepresentation]
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: "MessageLock", code: Int(status)) }
        return key
    }

    private static func secret(mine: Curve25519.KeyAgreement.PrivateKey, theirs: Data, keys: [String]) throws -> SymmetricKey {
        let other = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: theirs)
        let shared = try mine.sharedSecretFromKeyAgreement(with: other)
        return shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data("legend-member-notes".utf8),
                                              sharedInfo: Data(keys.sorted().joined(separator: "|").utf8), outputByteCount: 32)
    }

    static func seal(_ text: String, theirPublic: Data, keys: [String]) throws -> Data {
        let key = try secret(mine: myKey(), theirs: theirPublic, keys: keys)
        guard let box = try AES.GCM.seal(Data(text.utf8), using: key).combined else { throw NSError(domain: "MessageLock", code: -1) }
        return box
    }

    static func open(_ sealed: Data, theirPublic: Data, keys: [String]) throws -> String {
        let key = try secret(mine: myKey(), theirs: theirPublic, keys: keys)
        let data = try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: key)
        return String(decoding: data, as: UTF8.self)
    }
}
