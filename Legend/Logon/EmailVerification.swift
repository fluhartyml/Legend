//
//  EmailVerification.swift
//  Legend
//
//  Verify your email by link (amber A-118, checklist #45): Settings → Email → Verify My Email.
//
// REM: HIS DESIGN, 2026-11-02 ~20:2x: a member enters an email, a Worker emails a one-time link, and clicking it writes
// REM: an "email verified" record with the server-to-server key, so "a hacker or spammer cant enter a fake email address
// REM: and gain free access to send spam messages or oneliners". The Worker is repcrew-email-worker (Cloudflare,
// REM: deployed 2026-11-09, Rep Crew's container, Development until he deploys the schema).
// REM: HIS WORDS, #45 (build 57, as navyd1ver): "This should say an email has been sent please verify your email and sign
// REM: back in or contact the sysop" — so that is what shows after the link is sent (head coach = Sysop in shipped text).
// REM: A-118 was parked to the end of the sheet; his word 2026-11-13: "we are working on it now".
// REM: · TRUST: only an EmailVerified record the developer account wrote counts — the Worker writes "as the developer who
// REM:   created the key", and CloudKit (not the record's own words) says who wrote it. Same rule as LegendKey.
// REM: · THE LADDER (Access.swift, his "yes use 11 12 and 13"): Apple sign-in 11, + email 12, + location and email 13.
// REM:   A ZIP read from your location alone stays 13, as before, so nobody drops a level (Claude's call).
// REM: · XP (Rewards.swift, amber 294): 10 for email, and the +50 bonus once both location and email are verified.
// REM: · A CHANGED EMAIL IS VERIFIED AGAIN. His word 2026-11-14 08:1x, "yes", and why: "if not then its a back door for
// REM:   someone to use an unverified email address". Verified now means verified FOR AN ADDRESS: the Worker's record
// REM:   holds emailHash (sha256 of the lowercased address), and you count as verified only while your saved email
// REM:   (Board.myEmail, the one on your page) hashes to it. Change the email and you drop to unverified (level, 10 points
// REM:   and the +50 go with it) until a new link is tapped. Claude's call: the address you verify BECOMES your saved
// REM:   email, so there is only ever one "your email". If saving it fails you stay unverified and it retries next refresh.

#if !os(tvOS)
import CloudKit
import CryptoKit
import Foundation

enum EmailVerification {
    static let worker = URL(string: "https://repcrew-email-worker.michael-fluharty.workers.dev")!
    /// Kept per person (their Rep Crew ID) so the level and XP don't wait on iCloud, and the 10 points count once.
    /// Per person, not per device: another iCloud account on this device starts unverified (A-295, start fresh).
    static func verifiedOnKey(_ crewKey: String) -> String { "emailVerifiedOn.\(crewKey)" }
    /// The address that was verified. Your saved email must still match it.
    static func verifiedAddressKey(_ crewKey: String) -> String { "emailVerifiedAddress.\(crewKey)" }
    /// The address the last link went to, until it's verified and saved as your email.
    static func pendingKey(_ crewKey: String) -> String { "emailPending.\(crewKey)" }

    /// Same as the Worker: trimmed, lowercased.
    static func normalized(_ email: String) -> String { email.trimmingCharacters(in: .whitespaces).lowercased() }
    /// Same as the Worker's sha256hex.
    static func hash(_ email: String) -> String {
        SHA256.hash(data: Data(normalized(email).utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// What happened when you asked for a link.
    enum Sent: Equatable {
        case sent
        case failed(String)
    }

    /// Asks the Worker to email a one-time link to `email`.
    static func send(to email: String) async -> Sent {
        guard let key = await SharedChallenges.crewKey() else {
            return .failed("Sign in to iCloud on this device, then try again.")
        }
        var request = URLRequest(url: worker.appendingPathComponent("start"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 20
        request.httpBody = try? JSONEncoder().encode(["key": key, "email": email.trimmingCharacters(in: .whitespaces)])
        guard let (data, response) = try? await URLSession.shared.data(for: request) else {
            return .failed("Couldn't reach the server. Check your connection and try again.")
        }
        struct Answer: Decodable { let ok: Bool; let error: String? }
        let answer = try? JSONDecoder().decode(Answer.self, from: data)
        if (response as? HTTPURLResponse)?.statusCode == 200, answer?.ok == true {
            UserDefaults.standard.set(normalized(email), forKey: pendingKey(key))
            return .sent
        }
        return .failed(answer?.error ?? "The email couldn't be sent. Try again in a minute.")
    }

    /// True when the developer account's EmailVerified record for you exists AND matches your saved email.
    static func isVerified() async -> Bool {
        guard let key = await SharedChallenges.crewKey() else { return false }
        let defaults = UserDefaults.standard
        let current = await Board.myEmail().map(normalized)
        // Remembered: still verified while your email is the one that was verified. (No email read = nothing changed.)
        if defaults.object(forKey: verifiedOnKey(key)) != nil, let address = defaults.string(forKey: verifiedAddressKey(key)) {
            if current == nil || current == address { return true }
            forget(key)   // the email changed: verify again
        }
        guard let record = try? await SharedChallenges.space.record(for: CKRecord.ID(recordName: "emailverified-\(key)")),
              record["key"] as? String == key else { return false }
        // CloudKit names your own records' writer "__defaultOwner__" — only the developer reads their own that way.
        let writer: String? = record.creatorUserRecordID?.recordName
        let developer: String = LegendSeal.developerID
        let byDeveloper: Bool = writer == developer || (writer == CKCurrentUserDefaultName && key == developer)
        guard byDeveloper, let verifiedHash = record["emailHash"] as? String else { return false }
        let address: String
        if let current, hash(current) == verifiedHash {
            address = current
        } else if let pending = defaults.string(forKey: pendingKey(key)), hash(pending) == verifiedHash {
            // The link went to a new address: it becomes your saved email. Not saved = not verified yet.
            guard (try? await Board.setMyEmail(pending)) != nil else { return false }
            address = pending
        } else {
            forget(key)
            return false
        }
        defaults.removeObject(forKey: pendingKey(key))
        defaults.set(address, forKey: verifiedAddressKey(key))
        if defaults.object(forKey: verifiedOnKey(key)) == nil { defaults.set(Date.now, forKey: verifiedOnKey(key)) }
        return true
    }

    /// Unverified again: the level, the 10 points and the +50 wait for a new link.
    private static func forget(_ key: String) {
        UserDefaults.standard.removeObject(forKey: verifiedOnKey(key))
        UserDefaults.standard.removeObject(forKey: verifiedAddressKey(key))
    }

    /// The day your email was verified, for the 10 points (nil until then).
    static var verifiedOn: Date? {
        guard let key = UserDefaults.standard.string(forKey: "crewKey") else { return nil }
        return UserDefaults.standard.object(forKey: verifiedOnKey(key)) as? Date
    }
}
#endif
