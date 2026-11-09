//
//  MailEngine.swift
//  Legend
//
//  The mail engine: one module for every kind of mail on a Legend APP system, shaped after Apple Mail.
//  REM: his words, 2026-11-03: "the mail system should have archive or sub folders to organize received mail in" ·
//  "im thinking folders or sub folders like apple mail uses mailboxes apple mail should be the inspiration of the mail
//  subsystem including message bases the mail engine should handle both the message bases and private system wide
//  legend app wide" · "yes build the engine with sysop mail first".
//
//  Plan (his "yes"): (1) this engine, with Sysop Mail on it → (2) private mail, once its privacy is settled (the
//  public database is readable by any iCloud user, so private letters need encryption or the Worker) → (3) message
//  bases → (4) Net Mail across Legend APP through the Linchpin.
//
//  An ACCOUNT is one source of letters (Sysop Mail now). The engine never stores letters: the account loads them.
//  The engine keeps only how they're filed — read or not, which mailbox, and the mailboxes the user made — in
//  MailboxStore, which syncs across the user's own devices through iCloud key-value storage.
//  REM: CloudKit lets only a letter's writer change or delete it, which is why filing lives beside the letters
//  rather than on them (the same reason Sysop Mail's Read and Deleted were kept on the device).

import Foundation
import SwiftUI

/// One letter, whatever account it came from.
struct MailMessage: Identifiable, Equatable {
    let id: String
    let from: String
    /// Where a reply goes (an email address for Sysop Mail). Empty = no reply.
    let replyTo: String
    let text: String
    let sent: Date?
    /// A short line under the sender ("Suggestion", "Contact the Sysop").
    var tag: String = ""
    /// The sender's caller key, when they're a user on this board: their name opens their profile (amber 100).
    var fromKey: String = ""
}

/// A mailbox the account fills by rule, like Mail's smart mailboxes. Shown with the built-in ones.
struct SmartMailbox: Identifiable {
    let id: String
    let name: String
    let icon: String
    let matches: (MailMessage) -> Bool
}

/// One source of letters. Each plugs into the same mailboxes, list, reader and Move.
struct MailAccount {
    /// Names its filing in MailboxStore; never change it once shipped ("sysop").
    let key: String
    let name: String
    let load: () async throws -> [MailMessage]
    var smart: [SmartMailbox] = []
    /// Reply to a letter, or nil if this account can't reply.
    var reply: (@MainActor (MailMessage) -> Void)? = nil
}

/// Where a letter can be. Inbox, Archive and Trash are built in; the rest are the user's, by id.
enum MailPlace: Hashable {
    case inbox, archive, trash
    case folder(String)
    case smart(String)

    var stored: String? {
        switch self {
        case .inbox: return nil
        case .archive: return "archive"
        case .trash: return "trash"
        case .folder(let id): return "folder:\(id)"
        case .smart: return nil
        }
    }

    init(stored: String?) {
        switch stored {
        case nil: self = .inbox
        case "archive": self = .archive
        case "trash": self = .trash
        case let s? where s.hasPrefix("folder:"): self = .folder(String(s.dropFirst("folder:".count)))
        default: self = .inbox
        }
    }
}

/// A mailbox the user made. Nested by parent, as deep as they like.
struct MailFolder: Codable, Identifiable, Equatable {
    let id: String
    var name: String
    var parent: String?
}

/// How one account's letters are filed, for this user.
struct MailFiling: Codable, Equatable {
    var read: Set<String> = []
    /// Letter id → stored place; a letter not listed is in the Inbox.
    var places: [String: String] = [:]
    var folders: [MailFolder] = []
}

/// Every account's filing. Saved on the device and in iCloud key-value storage, so the user's other devices match.
@MainActor
final class MailboxStore: ObservableObject {
    static let shared = MailboxStore()
    @Published private(set) var filings: [String: MailFiling] = [:]
    private let cloud = NSUbiquitousKeyValueStore.default
    private static func storageKey(_ account: String) -> String { "mail.\(account)" }

    private init() {
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                               object: cloud, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reloadAll() }
        }
        cloud.synchronize()
    }

    func filing(_ account: String) -> MailFiling {
        if let f = filings[account] { return f }
        let f = loadFiling(account)
        filings[account] = f
        return f
    }

    private func loadFiling(_ account: String) -> MailFiling {
        let key = Self.storageKey(account)
        let data = cloud.data(forKey: key) ?? UserDefaults.standard.data(forKey: key)
        if let data, let f = try? JSONDecoder().decode(MailFiling.self, from: data) { return f }
        return MailFiling()
    }

    private func reloadAll() {
        for account in filings.keys { filings[account] = loadFiling(account) }
    }

    private func change(_ account: String, _ edit: (inout MailFiling) -> Void) {
        var f = filing(account)
        edit(&f)
        filings[account] = f
        guard let data = try? JSONEncoder().encode(f) else { return }
        let key = Self.storageKey(account)
        UserDefaults.standard.set(data, forKey: key)
        cloud.set(data, forKey: key)
        cloud.synchronize()
    }

    /// One-time: bring an account's old per-device Read and Deleted lists into the engine (Deleted → Trash).
    func adopt(_ account: String, read: Set<String>, deleted: Set<String>, flag: String) {
        guard !UserDefaults.standard.bool(forKey: flag) else { return }
        change(account) { f in
            f.read.formUnion(read)
            for id in deleted where f.places[id] == nil { f.places[id] = MailPlace.trash.stored }
        }
        UserDefaults.standard.set(true, forKey: flag)
    }

    func isRead(_ account: String, _ id: String) -> Bool { filing(account).read.contains(id) }
    func setRead(_ account: String, _ id: String, _ on: Bool) {
        guard isRead(account, id) != on else { return }
        change(account) { f in if on { f.read.insert(id) } else { f.read.remove(id) } }
    }

    func place(_ account: String, _ id: String) -> MailPlace { MailPlace(stored: filing(account).places[id]) }
    func move(_ account: String, _ id: String, to place: MailPlace) {
        change(account) { f in f.places[id] = place.stored }
    }

    func folders(_ account: String, in parent: String?) -> [MailFolder] {
        filing(account).folders.filter { $0.parent == parent }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func folder(_ account: String, _ id: String) -> MailFolder? { filing(account).folders.first { $0.id == id } }

    @discardableResult
    func newFolder(_ account: String, named name: String, in parent: String?) -> MailFolder {
        let folder = MailFolder(id: UUID().uuidString, name: name, parent: parent)
        change(account) { f in f.folders.append(folder) }
        return folder
    }

    func rename(_ account: String, _ id: String, to name: String) {
        change(account) { f in if let i = f.folders.firstIndex(where: { $0.id == id }) { f.folders[i].name = name } }
    }

    /// Removes a mailbox and every mailbox inside it. REM: no letter is ever lost with it — its letters go to the
    /// mailbox it sat in (or the Inbox), never to the Trash.
    func deleteFolder(_ account: String, _ id: String) {
        change(account) { f in
            guard let gone = f.folders.first(where: { $0.id == id }) else { return }
            var doomed: Set<String> = [id]
            var grew = true
            while grew {
                let more = Set(f.folders.filter { $0.parent.map(doomed.contains) == true }.map(\.id))
                grew = !more.isSubset(of: doomed)
                doomed.formUnion(more)
            }
            let landing = gone.parent.map { MailPlace.folder($0).stored } ?? MailPlace.inbox.stored
            for (letter, stored) in f.places where doomed.contains(where: { MailPlace.folder($0).stored == stored }) {
                f.places[letter] = landing
            }
            f.folders.removeAll { doomed.contains($0.id) }
        }
    }

    /// Every mailbox a letter could go to, with its depth, in tree order (for Move and the new-mailbox picker).
    func tree(_ account: String) -> [(folder: MailFolder, depth: Int)] {
        var out: [(MailFolder, Int)] = []
        func walk(_ parent: String?, _ depth: Int) {
            for f in folders(account, in: parent) { out.append((f, depth)); walk(f.id, depth + 1) }
        }
        walk(nil, 0)
        return out
    }
}
