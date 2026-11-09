//
//  ChallengeLibrary.swift
//  Legend
//
//  Challenges → Library: every public challenge ever made, newest first, each with Start Again (your own copy, same
//  exercises, goals and days, starting today).
//
//  REM: amber 222 (checklist #12, Rep Crew e71c3bd). Settled 2026-11-08: Rep Crew's features merge into Legend. Private
//  REM: challenges stay out (Rep Crew's REM: a crew that made its challenge private shouldn't find it listed for strangers).
//  REM: PARKED part: Rep Crew's "a coach can remove one" writes a LibraryHidden record trusted by the coach's Rep Crew
//  REM: iCloud ID. That type isn't in Rep Crew's schema file, and Legend's Sysop / Co-Sysops are Legend board keys that
//  REM: Rep Crew's container can't match. His word 2026-11-08 21:3x: "icloud container mods should wait till the
//  REM: transition back to repcrew" — so Remove comes with the move back to Rep Crew.
//  REM: Rep Crew's iCloud container (his word 2026-11-08 21:1x/21:2x).
//

import CloudKit
import SwiftData
import SwiftUI

extension SharedChallenges {
    /// Every public challenge, newest first. endsAt is queryable and sortable in Rep Crew's Production schema.
    static func library(crewKey: String) async -> [SharedChallenge] {
        let query = CKQuery(recordType: "CrewChallenge", predicate: NSPredicate(format: "endsAt >= %@", Date.distantPast as NSDate))
        query.sortDescriptors = [NSSortDescriptor(key: "endsAt", ascending: false)]
        guard var (results, cursor) = try? await space.records(matching: query, resultsLimit: 200) else { return [] }
        var records = results.compactMap { try? $0.1.get() }
        while let next = cursor, let (more, nextCursor) = try? await space.records(continuingMatchFrom: next, resultsLimit: 200) {
            records += more.compactMap { try? $0.1.get() }
            (results, cursor) = (more, nextCursor)
        }
        return records.compactMap { record -> SharedChallenge? in
            guard (record["isPublic"] as? Int ?? 1) != 0 else { return nil }
            return shared(from: record, crewKey: crewKey)
        }
    }
}

struct ChallengeLibraryScreen: View {
    @Environment(\.modelContext) private var context
    @State private var listings: [SharedChallenge] = []
    @State private var loaded = false
    @State private var started: String?

    var body: some View {
        List {
            if let started {
                Text("\(started) is one of your challenges now, starting today.").font(AppFont.body)
            }
            if !loaded {
                ProgressView().frame(maxWidth: .infinity)
            } else if listings.isEmpty {
                EmptyLine("No public challenges yet. Make one public and it shows here for everyone.", icon: "books.vertical")
            }
            ForEach(listings) { listing in
                VStack(alignment: .leading, spacing: 6) {
                    Text(listing.title).font(AppFont.bodyBold)
                    Text("\(listing.leaderName.isEmpty ? "A member" : listing.leaderName) · \(listing.days) days")
                        .font(AppFont.body).foregroundStyle(.secondary)
                    Text(listing.goals.map(\.name).joined(separator: ", ")).font(AppFont.body).foregroundStyle(.secondary)
                    #if !os(tvOS)
                    Button { startAgain(listing) } label: {
                        Label("Start Again", systemImage: "arrow.clockwise").font(AppFont.bodyBold)
                    }
                    .buttonStyle(.bordered)
                    .tint(ButtonBlue.text)
                    #endif
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("Library")
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        if let key = await SharedChallenges.crewKey() { listings = await SharedChallenges.library(crewKey: key) }
        loaded = true
    }

    /// Your own copy, starting today; public, like New Challenge's default.
    private func startAgain(_ listing: SharedChallenge) {
        let copy = Challenge(title: listing.title, startDate: .now, days: listing.days)
        copy.isPublic = true
        context.insert(copy)
        for (order, goal) in listing.goals.enumerated() {
            let g = ExerciseGoal(name: goal.name, dailyTarget: goal.target, order: order)
            g.unitName = ExerciseUnit(stored: goal.unit).rawValue
            g.challenge = copy
            context.insert(g)
        }
        try? context.save()
        started = listing.title
    }
}
