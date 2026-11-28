//
//  PreferredContact.swift
//  Legend
//
//  Your preferred way to be reached, and the one button that starts it — on each Crew List card and on a user's page.
//
//  REM: CHECKLIST #45 + #99 (Rep Crew CrewDirectory.swift, 8acf247 … 98ddd47), his "yes build both in legend" 2026-11-27
//  REM: 21:5x. Rep Crew's words, his 2026-10-23: "maybe it displays prefered contact method on the directory list but if
//  REM: you click on the name it opens the profile" · "on the directory ... it has greyed out facetime video.... that
//  REM: should be a link without having to open the contact" · "its not only facetime because i chose facetime as my
//  REM: prefered contact method". Row 99, his Rep Crew feedback 2026-11-18: "Why isnt prefers FaceTime clickable" — so the
//  REM: preference is always a button, never a gray label.
//  REM: The CHOICE is plain (LegendProfile `preferred`, STRING — a new field: the first Debug save makes it in Development;
//  REM: Deploy Schema Changes is his click). The ADDRESS keeps its own privacy: a Coaches-only phone or hidden email opens
//  REM: only for its readers (LegendSeal), so the button shows only when this viewer can actually use it.
//

#if !os(tvOS)
import CloudKit
import SwiftUI

/// A way to reach someone, as they chose it in Settings → Phone.
enum ContactMethod: String, CaseIterable, Identifiable {
    case call, text, email, facetime, facetimeAudio
    var id: String { rawValue }

    var title: String {
        switch self {
        case .call: return "Call"
        case .text: return "Text"
        case .email: return "Email"
        case .facetime: return "FaceTime Video"
        case .facetimeAudio: return "FaceTime Audio"
        }
    }

    var systemImage: String {
        switch self {
        case .call: return "phone.fill"
        case .text: return "message.fill"
        case .email: return "envelope.fill"
        case .facetime: return "video.fill"
        case .facetimeAudio: return "phone.circle.fill"
        }
    }
}

/// What this viewer can read of someone's contact details.
struct LegendContact: Equatable {
    var phone: String?
    var email: String?
    var facetime: String?
    var preferred: ContactMethod?

    private static func clean(_ text: String?) -> String? {
        let t = text?.trimmingCharacters(in: .whitespaces) ?? ""
        return t.isEmpty ? nil : t
    }

    /// The link that starts their preferred way straight away, only when this viewer has what it needs.
    var link: URL? {
        guard let preferred else { return nil }
        let digits = phone.map { $0.filter { $0.isNumber || $0 == "+" } }
        let handle = facetime?.replacingOccurrences(of: " ", with: "")
        switch preferred {
        case .call: return digits.flatMap { $0.isEmpty ? nil : URL(string: "tel:\($0)") }
        case .text: return digits.flatMap { $0.isEmpty ? nil : URL(string: "sms:\($0)") }
        case .email: return email.flatMap { URL(string: "mailto:\($0)") }
        case .facetime: return handle.flatMap { URL(string: "facetime:\($0)") }
        case .facetimeAudio: return handle.flatMap { URL(string: "facetime-audio:\($0)") }
        }
    }

    /// Everyone's contact details at once, from their LegendProfile records (one fetch), opened where this device is a reader.
    static func load(_ callers: [Caller]) async -> [String: LegendContact] {
        guard !callers.isEmpty else { return [:] }
        let ids = callers.map { CKRecord.ID(recordName: "legendprofile.\($0.id)") }
        let found = (try? await LegendSeal.database.records(for: ids)) ?? [:]
        let me = await LegendSeal.myID()
        var out: [String: LegendContact] = [:]
        for caller in callers {
            var contact = LegendContact(email: clean(caller.publicEmail), facetime: clean(caller.contactAddress))
            if case .success(let record)? = found[CKRecord.ID(recordName: "legendprofile.\(caller.id)")] {
                contact.preferred = (record["preferred"] as? String).flatMap(ContactMethod.init(rawValue:))
                contact.phone = clean(record["phone"] as? String)
                if let sealed = record["sealed"] as? Data, let me, let p = LegendSeal.open(LegendPrivate.self, sealed, as: me) {
                    contact.phone = contact.phone ?? clean(p.phone)
                    contact.email = contact.email ?? clean(p.email)
                }
            }
            out[caller.id] = contact
        }
        return out
    }
}

/// One full-width button for that person's own preferred way. No preference, or nothing this viewer can use → nothing.
struct PreferredContactButton: View {
    let contact: LegendContact?

    var body: some View {
        if let contact, let method = contact.preferred, let url = contact.link {
            Link(destination: url) {
                Label(method.title, systemImage: method.systemImage)
                    .font(AppFont.bodyBold)
                    .frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel(method.title)
            .accessibilityHint("Their preferred way to be reached")
        }
    }
}

/// A user's page: their preferred way, as a button (checklist #99).
struct PreferredContactRow: View {
    let caller: Caller
    @State private var contact: LegendContact?

    var body: some View {
        PreferredContactButton(contact: contact)
            .task { contact = await LegendContact.load([caller])[caller.id] }
    }
}
#endif
