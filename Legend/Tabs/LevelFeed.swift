//
//  LevelFeed.swift
//  Legend
//
//  The Feed tab's Your Level: Rep Crew's Lobby, the shared feed filtered by fitness level.
//
//  REM: amber 283 (checklist #73, Rep Crew 662decc). Settled 2026-11-08: Rep Crew's features merge into Legend ("legend
//  REM: bbs is the tie breaker"), and the sheet puts the Lobby on Legend's public Feed tab, so it's a third tab there
//  REM: beside Everything and Following, not a new screen.
//  REM: From the Smitty session recording, 2026-10-29: "how your Instagram shows you stuff that you wanna see … beginner
//  REM: stuff if you're a beginner … harder stuff if you're [intermediate] … that's where the grouping would come to play
//  REM: … for the public feed". His "please code the feed by level". The Lobby is for "progress questions answers
//  REM: struggles achievements solutions" · "its the users story to tell". Posting is always optional.
//  REM: NO NEW iCLOUD TYPE (his word 21:3x). Legend's own Post records have no level field, and adding one is a schema
//  REM: change, so this reads and writes Rep Crew's Lobby itself: a CrewMessage, kind "post", on board "lobby" in Rep
//  REM: Crew's container, details as JSON in the text. Legend and Rep Crew people share one Lobby.
//  REM: The level is the one each person picks (FitnessLevel, same key as Settings → Your Level): "the user can overide".
//  REM: Nothing from Apple Health goes into a post (his rule: no Health data is shared unless the member chooses).
//  REM: PHOTOS: Rep Crew checks every Lobby photo with its sensitive-content filter, before posting and before showing.
//  REM: Legend has no filter yet (269, parked for him), so Legend neither posts nor shows Lobby photos. A post that is
//  REM: only a photo is left out here; its text and YouTube link show when it has them.
//  REM: Removing: your own post is deleted. Someone else's is removed with a MessageRemoval record, as Rep Crew does, and
//  REM: Rep Crew honors only removals by him or a coach he granted (CoachGrant), so only they see Remove on others' posts.
//  REM: Hiding: Legend's blocks are Legend member keys, which Rep Crew's container doesn't know (same gap as 214), so
//  REM: Hide Their Posts is its own list here, kept on this device.
//

import CloudKit
import SwiftUI

/// What a Lobby post is about. Same raw values as Rep Crew's LobbyTopic.
enum LobbyTopic: String, CaseIterable, Identifiable, Codable {
    case accomplishment, progress, question, struggle, advice, solution
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .accomplishment: "trophy.fill"
        case .progress: "chart.line.uptrend.xyaxis"
        case .question: "questionmark.bubble.fill"
        case .struggle: "figure.fall"
        case .advice: "lightbulb.fill"
        case .solution: "checkmark.bubble.fill"
        }
    }
}

/// The JSON in a Lobby post's text. Same fields as Rep Crew's LobbyPostDetails.
struct LobbyPostDetails: Codable, Equatable {
    var topic = LobbyTopic.progress.rawValue
    var level = FitnessLevel.beginner.rawValue
    var text = ""
    var youtube: String? = nil
    var photoID: String? = nil
}

struct LobbyPost: Identifiable, Equatable {
    let id: String
    let senderID: String
    let senderName: String
    let sentAt: Date
    let details: LobbyPostDetails
    var level: FitnessLevel { FitnessLevel(rawValue: details.level) ?? .beginner }
    var topic: LobbyTopic { LobbyTopic(rawValue: details.topic) ?? .progress }
    /// What Legend can show: the words and the YouTube link (no photos, see the REM above).
    var hasShowable: Bool {
        !details.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || youtubeURL != nil
    }
    var youtubeURL: URL? { details.youtube.flatMap(LobbyPost.youtubeURL) }

    /// A YouTube video link (youtube.com/watch, youtu.be, /shorts/, /embed/), or nil.
    static func youtubeURL(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed.contains("://") ? trimmed : "https://\(trimmed)"),
              let host = url.host?.lowercased() else { return nil }
        let isYouTube = host == "youtu.be" || host == "youtube.com" || host.hasSuffix(".youtube.com")
        guard isYouTube else { return nil }
        if host == "youtu.be" { return url.path.count > 1 ? url : nil }
        if url.path.hasPrefix("/shorts/") || url.path.hasPrefix("/embed/") || url.path.hasPrefix("/live/") { return url }
        let hasVideo = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.contains { $0.name == "v" && !($0.value ?? "").isEmpty }
        return hasVideo == true ? url : nil
    }
}

/// People whose Lobby posts you've hidden, on this device (Rep Crew member IDs).
enum LobbyHidden {
    static let key = "lobbyHiddenSenders"
    static var ids: Set<String> { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
    static func hide(_ id: String) { UserDefaults.standard.set(Array(ids.union([id])), forKey: key) }
}

// MARK: - iCloud (Rep Crew's container)

extension SharedChallenges {
    static let lobbyBoard = "lobby"
    /// His iCloud user ID in Rep Crew's container (Rep Crew GodMode.ids): the only one whose coach grants count.
    static let headCoachIDs: Set<String> = ["_9c345d5e0487de171f04792dc4b88366"]

    /// Him, plus the coaches he granted. Grants written by anyone else don't count (Rep Crew GodMode.loadCoaches).
    static func lobbyModerators(crewKey: String) async -> Set<String> {
        let query = CKQuery(recordType: LegendTypes.coachGrant, predicate: NSPredicate(value: true))
        var found = headCoachIDs
        guard let (results, _) = try? await space.records(matching: query, resultsLimit: 200) else { return found }
        for record in results.compactMap({ try? $0.1.get() }) {
            guard let by = creator(of: record, crewKey: crewKey), headCoachIDs.contains(by),
                  let id = record["coachID"] as? String else { continue }
            found.insert(id)
        }
        return found
    }

    /// Every Lobby post, newest first, minus people you hid and posts he or a coach removed.
    /// A post counts only when its sender made it.
    static func lobbyPosts(crewKey: String, moderators: Set<String>) async -> [LobbyPost]? {
        let query = CKQuery(recordType: LegendTypes.crewMessage, predicate: NSPredicate(format: "crewID == %@", lobbyBoard))
        guard let (results, _) = try? await space.records(matching: query, resultsLimit: 300) else { return nil }
        let removals = CKQuery(recordType: LegendTypes.messageRemoval, predicate: NSPredicate(format: "crewID == %@", lobbyBoard))
        let removed: Set<String> = await {
            guard let (found, _) = try? await space.records(matching: removals, resultsLimit: 300) else { return [] }
            return Set(found.compactMap { try? $0.1.get() }
                .filter { creator(of: $0, crewKey: crewKey).map(moderators.contains) == true }
                .compactMap { $0["messageID"] as? String })
        }()
        let hidden = LobbyHidden.ids
        return results.compactMap { id, result -> LobbyPost? in
            guard let record = try? result.get(), record["kind"] as? String == "post",
                  let sender = record["senderID"] as? String, creator(of: record, crewKey: crewKey) == sender,
                  !removed.contains(id.recordName), !hidden.contains(sender),
                  let text = record["text"] as? String,
                  let details = try? JSONDecoder().decode(LobbyPostDetails.self, from: Data(text.utf8)) else { return nil }
            return LobbyPost(id: id.recordName, senderID: sender, senderName: record["senderName"] as? String ?? "",
                             sentAt: record["sentAt"] as? Date ?? record.creationDate ?? .distantPast, details: details)
        }
        .sorted { $0.sentAt > $1.sentAt }
    }

    /// Shares a post to the Lobby, as Rep Crew writes one.
    static func postToLobby(_ details: LobbyPostDetails, senderName: String, crewKey: String) async -> Bool {
        guard let json = try? JSONEncoder().encode(details), let text = String(data: json, encoding: .utf8) else { return false }
        let record = CKRecord(recordType: LegendTypes.crewMessage)
        record["crewID"] = lobbyBoard
        record["text"] = text
        record["senderID"] = crewKey
        record["senderName"] = senderName
        record["kind"] = "post"
        record["toID"] = CrewMessage.everyone
        record["sentAt"] = Date.now
        record["title"] = senderName
        return (try? await space.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)) != nil
    }

    /// Your own post is deleted; a moderator's removal of someone else's is a MessageRemoval record (Rep Crew's way).
    static func removeLobbyPost(_ post: LobbyPost, crewKey: String) async -> Bool {
        do {
            if post.senderID == crewKey {
                _ = try await space.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: post.id)])
            } else {
                let record = CKRecord(recordType: LegendTypes.messageRemoval, recordID: CKRecord.ID(recordName: "removed.\(post.id)"))
                record["crewID"] = lobbyBoard
                record["messageID"] = post.id
                record["removedBy"] = crewKey
                _ = try await space.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
            }
            return true
        } catch {
            return false
        }
    }
}

// MARK: - Your Level

/// The Feed tab's third tab. Shown inside the Feed's MenuFrame list.
struct LevelFeed: View {
    @EnvironmentObject private var session: Session
    @AppStorage(FitnessLevel.key) private var myLevel = FitnessLevel.beginner.rawValue
    /// "mine" (your level, the default) or "all". Same key as Rep Crew's Lobby filter.
    @AppStorage("lobbyFilter") private var filter = "mine"
    @State private var posts: [LobbyPost] = []
    @State private var crewKey: String?
    @State private var moderators: Set<String> = []
    @State private var loaded = false
    @State private var noICloud = false
    @State private var failed = false
    @State private var composing = false
    @State private var removing: LobbyPost?

    private var level: FitnessLevel { FitnessLevel(rawValue: myLevel) ?? .beginner }
    /// His recording: beginners see beginner posts; each level sees its own. "All levels" shows everything.
    private var shown: [LobbyPost] {
        posts.filter { $0.hasShowable && (filter == "all" || $0.level == level) }
    }
    private var canModerate: Bool { crewKey.map(moderators.contains) == true }

    var body: some View {
        Section {
            Picker(selection: $myLevel) {
                ForEach(FitnessLevel.allCases) { Text($0.title).font(AppFont.body).tag($0.rawValue) }
            } label: {
                Text("Your level").font(AppFont.bodyBold)
            }
            .accessibilityIdentifier("lobbyLevel")
            Picker(selection: $filter) {
                Text("\(level.title) posts").font(AppFont.body).tag("mine")
                Text("All levels").font(AppFont.body).tag("all")
            } label: {
                Text("Showing").font(AppFont.bodyBold)
            }
            .accessibilityIdentifier("lobbyShowing")
            #if !os(tvOS)
            if crewKey != nil {
                Button { composing = true } label: {
                    Label("Share at Your Level", systemImage: "square.and.pencil").font(AppFont.bodyBold)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .accessibilityIdentifier("lobbyShare")
            }
            #endif
        } footer: {
            Text("\(level.blurb). You see posts from people at your level; pick your level to match how you train. Sharing is always your choice.")
                .font(AppFont.body).foregroundStyle(.primary)
        }
        Section {
            if !loaded {
                ProgressView()
            } else if noICloud {
                Text("Sign in to iCloud in Settings to see posts by level.").font(AppFont.body).foregroundStyle(.secondary)
            } else if shown.isEmpty {
                Text(filter == "all" ? "Nothing shared yet." : "Nothing shared at \(level.title) yet. Try All levels.")
                    .font(AppFont.body).foregroundStyle(.secondary)
            }
            ForEach(shown) { post in row(post) }
            if failed {
                Text("That didn't go through. Check iCloud in Settings and try again.").font(AppFont.body)
            }
        } header: {
            Text(filter == "all" ? "All levels" : "\(level.title) posts").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
        .task { await load() }
        #if !os(tvOS)
        .sheet(isPresented: $composing) {
            LobbyComposer(level: level) { details in
                guard let crewKey else { return false }
                let name = session.me?.handle ?? "A member"
                let sent = await SharedChallenges.postToLobby(details, senderName: name, crewKey: crewKey)
                if sent { await load() }
                return sent
            }
        }
        #endif
        .confirmationDialog("Remove this post?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { post in
            Button("Remove Post", role: .destructive) {
                Task {
                    if let crewKey { failed = !(await SharedChallenges.removeLobbyPost(post, crewKey: crewKey)) }
                    await load()
                }
            }
        }
    }

    private func row(_ post: LobbyPost) -> some View {
        let mine = post.senderID == crewKey
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Label(post.topic.title, systemImage: post.topic.symbol).font(AppFont.bodyBold)
                Text("· \(post.level.title)").font(AppFont.body).foregroundStyle(.secondary)
            }
            let words = post.details.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !words.isEmpty { Text(words).font(AppFont.body) }
            #if !os(tvOS)
            if let url = post.youtubeURL {
                // REM: amber 289: leaving Legend asks once, then follows your choice (OutsideLinks.swift).
                OutsideLink(url: url) {
                    Label("Watch on YouTube", systemImage: "play.rectangle.fill").font(AppFont.bodyBold)
                }
                .buttonStyle(.borderless)
            }
            #endif
            Text("\(mine ? "You" : post.senderName) · \(post.sentAt.formatted(date: .abbreviated, time: .shortened))")
                .font(AppFont.body).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .contextMenu {
            if mine || canModerate {
                Button(role: .destructive) { removing = post } label: {
                    Label("Remove Post", systemImage: "trash")
                }
            }
            if !mine {
                Button {
                    LobbyHidden.hide(post.senderID)
                    posts.removeAll { $0.senderID == post.senderID }
                } label: {
                    Label("Hide Their Posts", systemImage: "eye.slash")
                }
            }
        }
    }

    private func load() async {
        guard let key = await SharedChallenges.crewKey() else {
            noICloud = true
            loaded = true
            return
        }
        crewKey = key
        noICloud = false
        moderators = await SharedChallenges.lobbyModerators(crewKey: key)
        if let found = await SharedChallenges.lobbyPosts(crewKey: key, moderators: moderators) {
            posts = found
            failed = false
        } else {
            failed = true
        }
        loaded = true
    }
}

// MARK: - Sharing

#if !os(tvOS)
private struct LobbyComposer: View {
    @Environment(\.dismiss) private var dismiss
    let level: FitnessLevel
    let post: (LobbyPostDetails) async -> Bool

    @State private var topic = LobbyTopic.progress
    @State private var text = ""
    @State private var link = ""
    @State private var sending = false
    @State private var failed = false

    private var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedLink: String { link.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var linkIsBad: Bool { !trimmedLink.isEmpty && LobbyPost.youtubeURL(trimmedLink) == nil }
    private var canPost: Bool { !sending && !linkIsBad && (!trimmedText.isEmpty || !trimmedLink.isEmpty) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $topic) {
                        ForEach(LobbyTopic.allCases) { Label($0.title, systemImage: $0.symbol).font(AppFont.body).tag($0) }
                    } label: {
                        Text("About").font(AppFont.bodyBold)
                    }
                    TextField("Tell your story", text: $text, axis: .vertical).font(AppFont.body).lineLimit(3...8)
                        .accessibilityIdentifier("lobbyText")
                } footer: {
                    Text("Shared with \(level.title)-level members, and anyone who views all levels.").font(AppFont.body)
                }
                Section {
                    TextField("YouTube link", text: $link)
                        .font(AppFont.body)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        #endif
                        .accessibilityIdentifier("lobbyLink")
                    if linkIsBad { Text("That isn't a YouTube video link.").font(AppFont.body) }
                }
                if failed {
                    Section { Text("It didn't post. iCloud didn't answer. Try again.").font(AppFont.body) }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Share at Your Level")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.font(AppFont.body) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Share") {
                        sending = true
                        failed = false
                        let details = LobbyPostDetails(topic: topic.rawValue, level: level.rawValue, text: trimmedText,
                                                       youtube: trimmedLink.isEmpty ? nil : trimmedLink)
                        Task {
                            if await post(details) { dismiss() } else { failed = true }
                            sending = false
                        }
                    }
                    .font(AppFont.bodyBold).disabled(!canPost)
                    .accessibilityIdentifier("lobbyPost")
                }
            }
        }
    }
}
#endif
