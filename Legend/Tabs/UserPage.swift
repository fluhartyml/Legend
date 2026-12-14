//
//  UserPage.swift
//  Legend
//
//  A user's page: two frames. The upper frame is their profile; the lower frame is a feed.
//  On your own Profile tab the profile edits in place and the feed is your PERSONAL feed: you, plus the people you follow
//  whose switch is on. On anyone else's page the feed is their own posts, if their feed is public or you're friends.
//  The Feed tab is the PUBLIC feed: every public post on the system.
//  REM: his words, 2026-11-01: "a profile you could imagine as two frames, an upper and a lower. the upper shows the users
//  profile and the lower shows the user feed" · "if a user created a post it would automatically embed in the users feed".
//  REM: his words, 2026-11-02: "the profile being in two frames the top frame being the actual profile being editable in
//  place and the feed underneath. i want that feed to be that users \"personal\" feed of only her and her friends she
//  follows. i want the feed tab to be the public feed of everyone" · "yes build it in legend first".
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

// REM: MAPPED WITH HIM 2026-11-14 (in chat, before any coding): each user has ONE home page with two views — the PUBLIC
// REM: view (what other members see: UserPage, profile on top, then their timeline, public or friends only) and the
// REM: OWNER'S private view, which is the Profile tab: "the owners private view is the profile page because only the user
// REM: can see their profile tab". Home is the accountability tab and the default; Profile is the social one (RootTabs).
import SwiftUI

/// The upper frame: who they are. On your own profile, your handle and real name edit in place, and you set your feed
/// public or private.
struct ProfileFrame: View {
    @EnvironmentObject private var session: Session
    let caller: Caller
    @State private var handle = ""
    @State private var realName = ""
    @State private var working = false
    @State private var problem: String?
    @State private var userNumber: Int?
    @State private var viewingPicture = false
    /// GV-120: a tap on your own banner or picture asks for a new one.
    @State private var pictureRequest: CallerPictureKind?
    @State private var isVerified = false
    /// REM: amber 253: iPhone, iPad and Apple TV only (PictureViewer.swift says why).
    private var canOpenPicture: Bool {
        #if canImport(UIKit)
        true
        #else
        false
        #endif
    }

    private var isMe: Bool { caller.id == session.myKey }
    /// Your own page, on a device that can pick photos (not Apple TV).
    private var canEditInPlace: Bool {
        #if os(tvOS)
        false
        #else
        isMe
        #endif
    }
    private var shown: Caller { isMe ? (session.me ?? caller) : caller }
    private var edited: Bool {
        let h = handle.trimmingCharacters(in: .whitespaces), r = realName.trimmingCharacters(in: .whitespaces)
        return !h.isEmpty && !r.isEmpty && (h != shown.handle || r != shown.realName)
    }

    var body: some View {
        Section {
            // REM: his feedback, build 56 (2026-11-02): "Why isn't there a banner image or an avatar profile picture here?"
            CallerHeader(key: caller.id, onPictureTap: canOpenPicture ? { viewingPicture = true } : nil,
                         onBannerTap: canEditInPlace ? { pictureRequest = .banner } : nil,
                         onAvatarTap: canEditInPlace ? { pictureRequest = .avatar } : nil)
                .listRowInsets(EdgeInsets())
                .padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 4) {
                if isMe {
                    // REM: his word, 2026-10-31 (Rep Crew, same design): "the profile the owning user sees should be edit in
                    // place for everything". Tap the name to change it; Save shows once something changed.
                    TextField("Crew member name", text: $handle).font(AppFont.title)
                        .accessibilityLabel("Your crew member name")
                    TextField("Real name", text: $realName).font(AppFont.body)
                        .accessibilityLabel("Your real name")
                } else {
                    HStack(spacing: 6) {
                        Text(shown.handle).font(AppFont.title)
                        VerifiedSeal(on: isVerified)   // amber 256
                    }
                    if !session.realName(of: shown).isEmpty { Text(session.realName(of: shown)).font(AppFont.body).foregroundStyle(.secondary) }
                }
                if session.system?.sysop == caller.id {
                    Text("Head Coach").font(AppFont.bodyBold)
                } else if session.system?.coSysops.contains(caller.id) == true {
                    Text("Coach").font(AppFont.bodyBold)
                }
                #if !os(tvOS)
                // REM: amber A-251: their phone — shared, or unlocked for them and the Sysop (LegendProfile.swift).
                LegendPhoneRow(legendKey: caller.id)
                // REM: checklist #99, his Rep Crew feedback 2026-11-18: "Why isnt prefers FaceTime clickable" — their
                // REM: preferred way is a button here, never a gray label (PreferredContact.swift, #45).
                if !isMe { PreferredContactRow(caller: caller) }
                #endif
                if !isMe {
                    if session.isFriend(caller.id) {
                        Text("Friends").font(AppFont.bodyBold)
                    } else if session.followers.contains(caller.id) {
                        Text("Follows you").font(AppFont.body).foregroundStyle(.secondary)
                    }
                }
                if !isMe, let email = shown.publicEmail {
                    Text(email).font(AppFont.body).foregroundStyle(.secondary)
                }
                if let since = shown.applied {
                    Text("Crew member since \(since.formatted(date: .long, time: .omitted))")
                        .font(AppFont.body).foregroundStyle(.secondary)
                }
                // REM: amber 250: the BBS user number, Sysop 01 (UserNumbers.swift).
                if let userNumber {
                    Text("Crew member \(Board.numberText(userNumber))").font(AppFont.body).foregroundStyle(.secondary)
                        .accessibilityIdentifier("userNumber")
                }
            }
            .padding(.vertical, 4)
            .task(id: caller.id) {
                userNumber = await Board.userNumber(of: caller.id, sysop: session.system?.sysop)
                isVerified = await session.verified([caller.id]).contains(caller.id)
            }
            #if canImport(UIKit)
            .fullScreenCover(isPresented: $viewingPicture) {
                if let image = CallerPictures.shared.avatars[caller.id] {
                    PictureViewer(image: image, name: shown.handle)
                }
            }
            #endif
            // REM: HIS WORD 2026-11-28 ~18:05 (build 272): your username, name and title sit at the top with the picture and
            // REM: banner; the picture choices come after, behind one Edit Pictures menu (CallerPictures.swift).
            if isMe { CallerPictureButtons(request: $pictureRequest) } else if session.isSysop { SysopPictureButtons(key: caller.id) }   // amber 258
            if isMe && (edited || working) {
                AutosaveStatus(working: working, dirty: edited)
            }
            if isMe {
                // REM: amber 150 / 150.1, Legend 65 (Nov 2): "The friends only or public needs to be more obvious oy a
                // REM: toggle?" — a big two-way switch with icons, not a menu row.
                VStack(alignment: .leading, spacing: 8) {
                    Text("Who sees your feed").font(AppFont.bodyBold)
                    Picker("Who sees your feed", selection: Binding(get: { shown.feedPrivate }, set: { on in Task { await setPrivate(on) } })) {
                        Label("Public", systemImage: "globe").tag(false)
                        Label("Friends only", systemImage: "person.2.fill").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .accessibilityIdentifier("feedPrivacy")
                }
            }
            if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
        } header: {
            Text("Profile").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            if isMe {
                Text(shown.feedPrivate
                     ? "Only your friends see your posts. A friend is someone you follow who follows you back."
                     : "Everyone on \(Client.place) sees your posts, in the feed on Home and on your page.")
                    .font(AppFont.body).foregroundStyle(.primary)
            }
        }
        .autosave(Binding(get: { [handle, realName] }, set: { handle = $0[0]; realName = $0[1] }), dirty: isMe && edited) {
            await saveName()
        }
        .onAppear { handle = shown.handle; realName = shown.realName }
        .onChange(of: shown) { _, now in handle = now.handle; realName = now.realName }
    }

    private func saveName() async {
        working = true
        problem = nil
        do {
            try await session.rename(handle: handle.trimmingCharacters(in: .whitespaces),
                                     realName: realName.trimmingCharacters(in: .whitespaces))
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }

    private func setPrivate(_ on: Bool) async {
        problem = nil
        do { try await session.setFeedPrivate(on) } catch { problem = Board.explain(error) }
    }
}

/// Follow, unfollow, and the "show in my feed" switch, for someone else's page.
struct FollowControls: View {
    @EnvironmentObject private var session: Session
    let caller: Caller
    @State private var working = false
    @State private var problem: String?

    private var isFollowing: Bool { session.following[caller.id] != nil }

    var body: some View {
        Section {
            Button { Task { await toggleFollow() } } label: {
                HStack {
                    Text(isFollowing ? "Unfollow \(caller.handle)"
                         : session.followers.contains(caller.id) ? "Follow \(caller.handle) back" : "Follow \(caller.handle)")
                        .font(AppFont.bodyBold)
                    Spacer()
                    if working { ProgressView() }
                }
            }
            .disabled(working)
            if isFollowing {
                Toggle(isOn: Binding(get: { session.following[caller.id] ?? true },
                                     set: { on in Task { await setShow(on) } })) {
                    Text("Show their posts in my feed").font(AppFont.body)
                }
            }
            if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
        } header: {
            Text("Follow").font(AppFont.body)
        } footer: {
            Text(session.isFriend(caller.id)
                 ? "You follow each other, so you're friends."
                 : isFollowing ? "If \(caller.handle) follows you back, you're friends."
                 : "\(caller.handle) is told you're following them, and can follow you back.")
                .font(AppFont.body)
        }
    }

    private func toggleFollow() async {
        working = true
        problem = nil
        do { try await session.setFollowing(caller.id, !isFollowing) } catch { problem = Board.explain(error) }
        working = false
    }

    private func setShow(_ on: Bool) async {
        problem = nil
        do { try await session.setShowInFeed(caller.id, on) } catch { problem = Board.explain(error) }
    }
}

/// Which feed the lower frame shows.
enum FeedKind: Equatable {
    /// One user's own posts (their page).
    case page(Caller)
    /// Your personal feed: you, plus the people you follow whose switch is on and whose feed you may read.
    case personal
    /// Your page's Others tab: people you follow whose switch is on (not you).
    /// REM: his words, 2026-11-02: "the personal feed on the users page should have two tabs too personal posts and other
    /// posts".
    case personalOthers
    /// The Feed tab's Everything: every post on the system you may read.
    case everyone
    /// The Feed tab's Following: only the people you follow.
    /// REM: his feedback, build 56 (2026-11-02): "The feed tab should have two feed tabs nested. Everything feeds and a
    /// people you follow feed".
    case following
}

/// The lower frame: a feed. Your own page and your personal feed hold the box you post from.
struct FeedFrame: View {
    @EnvironmentObject private var session: Session
    let kind: FeedKind
    @State private var posts: [Board.Post] = []
    @State private var handles: [String: String] = [:]
    @State private var loading = true
    @State private var draft = ""
    @State private var working = false
    @State private var problem: String?
    /// Community Notes on these posts, by post id.
    @State private var notes: [String: [Board.CommunityNote]] = [:]
    @State private var notesFor: Board.Post?
    /// Amber 152: the post being reported, and why.
    @State private var reportFor: Board.Post?
    @State private var reportReason = ""
    /// Note requests: post id → who asked.
    @State private var requests: [String: Set<String>] = [:]
    /// Pictures taken down (Board.takenDown), copied so this list redraws when a moderator acts.
    @State private var down: Set<String> = []

    private var showsPostBox: Bool {
        switch kind {
        case .page(let caller): caller.id == session.myKey
        case .personal: true
        case .everyone, .following, .personalOthers: false
        }
    }
    /// Posts from more than one person show who wrote each one.
    private var showsAuthors: Bool { if case .page = kind { false } else { true } }
    private var reloadKey: String {
        let id: String
        switch kind {
        case .page(let caller): id = caller.id
        case .personal: id = "personal"
        case .everyone: id = "everyone"
        case .following: id = "following"
        case .personalOthers: id = "personalOthers"
        }
        return "\(id)|\(session.following.sorted { $0.key < $1.key }.map { "\($0.key)\($0.value)" }.joined())|\(session.hidden.count)|\(session.followers.count)"
    }
    private var heading: String {
        switch kind {
        case .page: "Feed"
        case .personal: "Your Feed"
        case .everyone: "Everything"
        case .following: "Following"
        case .personalOthers: "Others"
        }
    }

    var body: some View {
        if showsPostBox {
            Section {
                TextField(text: $draft, prompt: Text("What's new?").foregroundStyle(.secondary), axis: .vertical) {
                    Text("New post")
                }
                .font(AppFont.body)
                .lineLimit(3...10)
                // REM: amber 150, Legend 65: "the post button should be half that size" — a compact button at the right.
                HStack {
                    Spacer()
                    if working { ProgressView() }
                    Button { Task { await post() } } label: {
                        Label("Post", systemImage: "paperplane.fill").font(AppFont.bodyBold)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(ButtonBlue.filled)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || working)
                }
            } header: {
                Text("New post").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                Text(session.me?.feedPrivate == true
                     ? "Your posts show here and to your friends."
                     : "Your posts show here, on your page, and in the feed on Home.")
                    .font(AppFont.body).foregroundStyle(.primary)
            }
        }
        Section {
            if case .page(let caller) = kind, caller.id != session.myKey, !session.canSeeFeed(of: caller) {
                Text(session.blocked.contains(caller.id)
                     ? "You've blocked \(caller.handle), so their posts are hidden."
                     : "\(caller.handle) shares posts with friends only. If you follow each other, you'll see them here.")
                    .font(AppFont.body).foregroundStyle(.secondary)
            } else if loading {
                ProgressView()
            } else if posts.isEmpty {
                Text(emptyText).font(AppFont.body).foregroundStyle(.secondary)
            } else {
                ForEach(posts) { post in
                    VStack(alignment: .leading, spacing: 4) {
                        // REM: Amber 03.021, Michael Dec 14: "It says "you" changed "their" banner". A picture post is one sentence in the
                        // REM: reader's point of view: "You changed your banner." for me, "<display name> changed their banner." for others.
                        // REM: The name is the display handle, never the sealed real name.
                        if let sentence = pictureSentence(post) {
                            Text(sentence).font(AppFont.body)
                        } else {
                            if showsAuthors {
                                Text(post.author == session.myKey ? "You" : handles[post.author] ?? post.handle)
                                    .font(AppFont.bodyBold)
                            }
                            if !post.text.isEmpty { Text(post.text).font(AppFont.body) }
                        }
                        if let image = post.image, !pictureDown(post) { PostPicture(data: image) }
                        Text(post.posted?.formatted(date: .abbreviated, time: .shortened) ?? "")
                            .font(AppFont.body).foregroundStyle(.secondary)
                        ForEach((notes[post.id] ?? []).filter(\.isShown)) { note in CommunityNoteBox(note: note) }
                        let count = (notes[post.id] ?? []).count
                        let asked = requests[post.id] ?? []
                        // REM: LF-008: "'notes' is too vague" — every button here says Community Note,
                        // REM: stacked so the longer names never cut off.
                        VStack(alignment: .leading, spacing: 8) {
                            if count > 0 || session.can(.writeNotes) {
                                Button { notesFor = post } label: {
                                    Label(count == 0 ? (asked.isEmpty ? "Add a Community Note" : "Community Note Requested (\(asked.count))")
                                          : "Community Notes (\(count))", systemImage: "person.2.badge.plus")
                                        .font(AppFont.body)
                                }
                            }
                            if post.author != session.myKey, let me = session.myKey {
                                let mine = asked.contains(me)
                                Button { Task { await request(post, !mine) } } label: {
                                    Label(mine ? "Community Note Requested" : "Request a Community Note", systemImage: mine ? "flag.fill" : "flag")
                                        .font(AppFont.body)
                                }
                            }
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.vertical, 4)
                    // REM: tvOS has no swipe actions; there the long-press menu below deletes.
                    #if !os(tvOS)
                    .swipeActions {
                        if post.author == session.myKey {
                            Button(role: .destructive) { Task { await delete(post) } } label: { Text("Delete") }
                        }
                    }
                    #endif
                    .contextMenu {
                        if post.author == session.myKey {
                            Button(role: .destructive) { Task { await delete(post) } } label: { Text("Delete") }
                        }
                        // REM: amber 152 / 152.1, Legend 65 (Nov 2): "It skould be a long press or right click on a note or at
                        // REM: the posting ... Reporting a post should be there too."
                        if post.author != session.myKey, let me = session.myKey {
                            let mine = (requests[post.id] ?? []).contains(me)
                            Button { Task { await request(post, !mine) } } label: {
                                Label(mine ? "Cancel Community Note Request" : "Request a Community Note", systemImage: mine ? "flag.slash" : "flag")
                            }
                            Button(role: .destructive) { reportReason = ""; reportFor = post } label: {
                                Label("Report Post", systemImage: "exclamationmark.bubble")
                            }
                        }
                        // REM: a moderator can't delete someone else's record (CloudKit), so a Takedown hides the
                        // picture everywhere, as in Users' Media. The post's words stay.
                        if post.image != nil, session.can(.moderateMedia) {
                            let down = down.contains(post.id)
                            Button(role: down ? nil : .destructive) { Task { await takeDown(post, !down) } } label: {
                                Text(down ? "Restore Picture" : "Take Down Picture")
                            }
                        }
                    }
                }
            }
            if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
        } header: {
            Text(heading).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        }
        .task(id: reloadKey) { await load() }
        .alert("Report this post", isPresented: Binding(get: { reportFor != nil }, set: { if !$0 { reportFor = nil } })) {
            TextField("What's wrong with it?", text: $reportReason)
            Button("Send to the Head Coach") { if let post = reportFor { Task { await report(post) } }; reportFor = nil }
            Button("Cancel", role: .cancel) { reportFor = nil }
        } message: {
            Text("Only the head coach reads reports. The writer isn't told who sent it.")
        }
        .sheet(item: $notesFor, onDismiss: { Task { await loadNotes() } }) { post in
            PostNotes(post: post, notes: notes[post.id] ?? [])
                .environmentObject(session)
        }
    }

    private func loadNotes() async {
        guard let myKey = session.myKey, let info = session.system else { return }
        if let fresh = try? await Board.notes(forPosts: posts.map(\.id), info: info, myKey: myKey) { notes = fresh }
        if let asked = try? await Board.noteRequests(myKey: myKey) { requests = asked }
    }

    /// Amber 152: a post report goes to the Sysop like a user report, with the post's words quoted.
    private func report(_ post: Board.Post) async {
        do {
            guard let author = try await Board.caller(post.author) else { return }
            let why = reportReason.trimmingCharacters(in: .whitespacesAndNewlines)
            try await Board.sendReport(on: author, from: session.me?.handle ?? "",
                                       reason: (why.isEmpty ? "Reported a post" : why) + "\n\nThe post: \(post.text)")
            session.log("%UN reported a post by \(author.handle)")
            problem = nil
        } catch {
            problem = Board.explain(error)
        }
    }

    private func request(_ post: Board.Post, _ on: Bool) async {
        guard let myKey = session.myKey else { return }
        do {
            try await Board.requestNote(on: post.id, on, myKey: myKey)
            if on { requests[post.id, default: []].insert(myKey) } else { requests[post.id]?.remove(myKey) }
        } catch {
            problem = Board.explain(error)
        }
    }

    private var emptyText: String {
        switch kind {
        case .page(let caller): caller.id == session.myKey ? "You haven't posted yet." : "\(caller.handle) hasn't posted yet."
        case .personal: "Nothing yet. Post something, or follow people from the Crew List."
        case .everyone: "No posts yet."
        case .following: "Nobody you follow has posted yet. Follow people from the Crew List."
        case .personalOthers: "Nothing from the people you follow yet. Follow people from the Crew List."
        }
    }

    /// Whose posts this feed holds, by the rules above.
    private func authors(myKey: String) async throws -> [String] {
        switch kind {
        case .page(let caller):
            return session.canSeeFeed(of: caller) ? [caller.id] : []
        case .personal, .everyone, .following, .personalOthers:
            let callers = try await Board.allCallers()
            handles = Dictionary(callers.map { ($0.id, $0.handle) }, uniquingKeysWith: { a, _ in a })
            if kind == .everyone {
                // Public feeds, plus friends-only feeds you may read (yours and your friends').
                return callers.filter { session.canSeeFeed(of: $0) }.map(\.id)
            }
            if kind == .personalOthers {
                return callers.filter { session.following[$0.id] == true && session.canSeeFeed(of: $0) }.map(\.id)
            }
            if kind == .following {
                return callers.filter { session.following[$0.id] != nil && session.canSeeFeed(of: $0) }.map(\.id)
            }
            let followed = callers.filter { session.following[$0.id] == true && session.canSeeFeed(of: $0) }.map(\.id)
            return [myKey] + followed
        }
    }

    private func load() async {
        guard let myKey = session.myKey else { loading = false; return }
        do {
            posts = try await Board.posts(byAny: authors(myKey: myKey), myKey: myKey)
            down = Board.takenDown
            problem = nil
            await loadNotes()
        } catch {
            problem = Board.explain(error)
        }
        loading = false
    }

    private func post() async {
        guard let myKey = session.myKey, let me = session.me else { return }
        working = true
        problem = nil
        do {
            try await Board.post(draft.trimmingCharacters(in: .whitespacesAndNewlines), handle: me.handle, myKey: myKey)
            session.log("%UN posted: \"\(String(draft.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120)))\"")
            draft = ""
            // REM: CloudKit's query index can lag a new record by a moment, so the feed reloads straight away.
            posts = try await Board.posts(byAny: authors(myKey: myKey), myKey: myKey)
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }

    /// The sentence for an automatic profile-picture or banner post, or nil for an ordinary post.
    private func pictureSentence(_ post: Board.Post) -> String? {
        guard let record = post.pictureOf else { return nil }
        let what = record.hasPrefix(CallerPictureKind.banner.rawValue) ? "banner" : "profile picture"
        if post.author == session.myKey { return "You changed your \(what)." }
        return "\(handles[post.author] ?? post.handle) changed their \(what)."
    }

    /// A post's picture is hidden if the post was taken down, or (for a profile-picture post) that picture was.
    private func pictureDown(_ post: Board.Post) -> Bool {
        down.contains(post.id) || post.pictureOf.map(down.contains) == true
    }

    private func takeDown(_ post: Board.Post, _ on: Bool) async {
        guard let myKey = session.myKey else { return }
        do {
            try await Board.takeDown(post.id, on, myKey: myKey)
            session.log(on ? "%UN took down a picture in a post by \(post.handle)" : "%UN restored a picture in a post by \(post.handle)")
            down = Board.takenDown
        } catch {
            problem = Board.explain(error)
        }
    }

    private func delete(_ post: Board.Post) async {
        do {
            try await Board.deletePost(post.id)
            posts.removeAll { $0.id == post.id }
        } catch {
            problem = Board.explain(error)
        }
    }
}

/// A post's picture, decoded once, fitted to the row.
struct PostPicture: View {
    let data: Data
    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 420)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .accessibilityLabel("Picture")
            } else {
                Color.secondary.opacity(0.15).frame(height: 160).clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
        .task(id: data) { image = BoardImages.cgImage(from: data) }
    }
}
