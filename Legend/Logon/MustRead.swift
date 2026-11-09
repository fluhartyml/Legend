//
//  MustRead.swift
//  Legend
//
//  Must-read announcements: the Sysop marks an announcement Must Read; on each caller's next open it covers the screen
//  until they scroll to the end and tap Accept. It can expire.
//
//  REM: amber 273 (checklist #63, Rep Crew d0797d9, e413800). Settled 2026-11-08: Rep Crew's features merge into Legend.
//  REM: Rep Crew's head coach posts must-reads; Legend's head coach is the Sysop, and Legend already has the Sysop's
//  REM: announcements (Logon Sequence), so a must-read is one of those with Must Read on (the tie breaker). Both new
//  REM: settings ride in the announcements' JSON on the System record: no iCloud schema change (his 21:3x).
//  REM: Rep Crew's word, 2026-10-25: new users get the backlog ("yes please"). Past its date it shows to no one.
//  REM: Accepted ones are remembered on this device. The Sysop never gets the cover.

import SwiftUI

extension Announcement {
    var isExpired: Bool { expires.map { $0 <= .now } ?? false }
}

enum MustRead {
    private static let acceptedKey = "legend-mustread-accepted"

    static var accepted: Set<String> {
        Set((UserDefaults.standard.string(forKey: acceptedKey) ?? "").split(separator: "\n").map(String.init))
    }

    static func accept(_ id: UUID) {
        UserDefaults.standard.set(accepted.union([id.uuidString]).sorted().joined(separator: "\n"), forKey: acceptedKey)
    }

    /// The must-reads this caller hasn't accepted, oldest first.
    @MainActor static func due(_ session: Session) -> [Announcement] {
        guard !session.isSysop, let list = session.system?.logon.announcements else { return [] }
        let done = accepted
        return list.filter { $0.mustRead && !$0.isExpired && !done.contains($0.id.uuidString) && session.passes($0.rule) }
            .sorted { $0.posted < $1.posted }
    }
}

/// How long a must-read lasts (a picker, so it works on Apple TV too).
enum MustReadLength: String, CaseIterable, Identifiable {
    case never, day, week, month
    var id: String { rawValue }
    var label: String {
        switch self {
        case .never: return "Never expires"
        case .day: return "Expires in a day"
        case .week: return "Expires in a week"
        case .month: return "Expires in a month"
        }
    }
    var expires: Date? {
        switch self {
        case .never: return nil
        case .day: return Calendar.current.date(byAdding: .day, value: 1, to: .now)
        case .week: return Calendar.current.date(byAdding: .day, value: 7, to: .now)
        case .month: return Calendar.current.date(byAdding: .month, value: 1, to: .now)
        }
    }
}

/// Covers the board with the next must-read until it's accepted.
struct MustReadCover: ViewModifier {
    @EnvironmentObject private var session: Session
    @Environment(\.scenePhase) private var scenePhase
    @State private var showing: Announcement?

    func body(content: Content) -> some View {
        content
            .task(id: session.system?.logon.announcements.map(\.id)) { showing = MustRead.due(session).first }
            .onChange(of: scenePhase) { _, phase in if phase == .active, showing == nil { showing = MustRead.due(session).first } }
            #if os(macOS)
            .sheet(item: $showing) { item in MustReadScreen(item: item) { done(item) } }
            #else
            .fullScreenCover(item: $showing) { item in MustReadScreen(item: item) { done(item) } }
            #endif
    }

    private func done(_ item: Announcement) {
        MustRead.accept(item.id)
        showing = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            showing = MustRead.due(session).first
        }
    }
}

struct MustReadScreen: View {
    let item: Announcement
    let accept: () -> Void
    @State private var reachedEnd = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Label("Must Read", systemImage: "megaphone.fill").font(AppFont.title)
                Text(item.posted.formatted(date: .long, time: .omitted)).font(AppFont.body).foregroundStyle(.secondary)
                Text(item.text).font(AppFont.body)
                Text("Scroll to the end, then accept to go on.").font(AppFont.body).foregroundStyle(.secondary)
                    .onAppear { reachedEnd = true }
                Button(action: accept) {
                    Text("Accept").font(AppFont.bodyBold).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!reachedEnd)
                .accessibilityIdentifier("mustReadAccept")
            }
            .padding(24)
        }
        .interactiveDismissDisabled()
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 420)
        #endif
    }
}
