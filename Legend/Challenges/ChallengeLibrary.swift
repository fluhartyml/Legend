//
//  ChallengeLibrary.swift
//  Legend
//
//  Challenges → Library: every public challenge ever made, newest first, each with Start Again (your own copy, same
//  exercises, goals and days, starting today).
//
//  REM: amber 222 (checklist #12, Rep Crew e71c3bd). Settled 2026-11-08: Rep Crew's features merge into Legend. Private
//  REM: challenges stay out (Rep Crew's REM: a crew that made its challenge private shouldn't find it listed for strangers).
//  REM: REMOVE — built 2026-11-09 at his word ("yes do the icloud lines first", "yes rep crews container"). Exactly Rep
//  REM: Crew's way (Rep Crew Library.swift): a LibraryHidden record named libraryHidden.<crewID> in Rep Crew's public
//  REM: database HIDES the challenge; the CrewChallenge record and every member's reps stay. It counts only when he or a
//  REM: coach he granted wrote it (the same people as the Lobby's moderators). LibraryHidden is already in Rep Crew's
//  REM: Production schema (Rep Crew seeded it 2026-10-25), so nothing needs deploying, and Rep Crew honors these too.
//  REM: Legend's Co-Sysops aren't Rep Crew coaches, so they don't get Remove here — Rep Crew could never trust it.
//  REM: To put one back: delete its LibraryHidden record in the CloudKit Console (Rep Crew's own rule).
//  REM: Rep Crew's iCloud container (his word 2026-11-08 21:1x/21:2x).
//

import CloudKit
import SwiftData
import SwiftUI

extension SharedChallenges {
    /// Every public challenge, newest first. endsAt is queryable and sortable in Rep Crew's Production schema.
    static func library(crewKey: String, moderators: Set<String>) async -> [SharedChallenge] {
        let query = CKQuery(recordType: LegendTypes.crewChallenge, predicate: NSPredicate(format: "endsAt >= %@", Date.distantPast as NSDate))
        query.sortDescriptors = [NSSortDescriptor(key: "endsAt", ascending: false)]
        guard var (results, cursor) = try? await space.records(matching: query, resultsLimit: 200) else { return [] }
        var records = results.compactMap { try? $0.1.get() }
        while let next = cursor, let (more, nextCursor) = try? await space.records(continuingMatchFrom: next, resultsLimit: 200) {
            records += more.compactMap { try? $0.1.get() }
            (results, cursor) = (more, nextCursor)
        }
        let listings = records.compactMap { record -> SharedChallenge? in
            guard (record["isPublic"] as? Int ?? 1) != 0 else { return nil }
            return shared(from: record, crewKey: crewKey)
        }
        let hidden = await libraryHidden(listings.map(\.id), crewKey: crewKey, moderators: moderators)
        return listings.filter { !hidden.contains($0.id) }
    }

    /// The challenges he or a coach removed from the Library — fetched by record name, so no index is needed.
    static func libraryHidden(_ crewIDs: [String], crewKey: String, moderators: Set<String>) async -> Set<String> {
        var hidden: Set<String> = []
        let ids = crewIDs.map { CKRecord.ID(recordName: "libraryHidden.\($0)") }
        for start in stride(from: 0, to: ids.count, by: 200) {
            guard let found = try? await space.records(for: Array(ids[start..<min(start + 200, ids.count)])) else { continue }
            for case let (_, .success(record)) in found {
                guard let by = creator(of: record, crewKey: crewKey), moderators.contains(by),
                      let crewID = record["crewID"] as? String else { continue }
                hidden.insert(crewID)
            }
        }
        return hidden
    }

    /// Hides a challenge from the Library for everyone. The challenge itself is untouched.
    static func hideFromLibrary(_ crewID: String) async -> String? {
        let record = CKRecord(recordType: LegendTypes.libraryHidden, recordID: CKRecord.ID(recordName: "libraryHidden.\(crewID)"))
        record["crewID"] = crewID
        record["hiddenAt"] = Date.now
        do {
            _ = try await space.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
            return nil
        } catch {
            return "Couldn't remove it from the Library: \(error.localizedDescription)"
        }
    }
}

struct ChallengeLibraryScreen: View {
    @Environment(\.modelContext) private var context
    @State private var listings: [SharedChallenge] = []
    @State private var loaded = false
    @State private var started: String?
    @State private var canRemove = false
    @State private var removing: SharedChallenge?
    @State private var problem: String?

    var body: some View {
        List {
            if let started {
                Text("\(started) is one of your challenges now, starting today.").font(AppFont.body)
            }
            if let problem { Text(problem).font(AppFont.body) }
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
                    // REM: 222 — his Rep Crew ruling 10-26, "a coach being able to delete from the library". Hides only.
                    if canRemove {
                        Button(role: .destructive) { removing = listing } label: {
                            Label("Remove from Library", systemImage: "eye.slash").font(AppFont.body)
                        }
                        .accessibilityIdentifier("libraryRemove")
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("Library")
        .confirmationDialog("Remove “\(removing?.title ?? "")” from the Library?",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button("Remove for Everyone", role: .destructive) {
                guard let listing = removing else { return }
                Task {
                    problem = await SharedChallenges.hideFromLibrary(listing.id)
                    if problem == nil { listings.removeAll { $0.id == listing.id } }
                }
            }
        } message: {
            Text("It's hidden from the Library for everyone. The challenge and everyone's reps stay.")
        }
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        if let key = await SharedChallenges.crewKey() {
            let moderators = await SharedChallenges.lobbyModerators(crewKey: key)
            canRemove = moderators.contains(key)
            listings = await SharedChallenges.library(crewKey: key, moderators: moderators)
        }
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
