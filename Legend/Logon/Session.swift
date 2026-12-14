//
//  Session.swift
//  Legend
//
//  Where you are in the logon sequence (Renegade's LOGON.PAS): Shuttle → Application (new callers) → on the board.
//  REM: the plan is Workshop/Rep-Crew-Menu-Tree-DRAFT-2026-10-30.html, lines 001–009, "BEFORE YOU'RE IN".
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import AuthenticationServices
import Foundation
import Security

@MainActor
final class Session: ObservableObject {
    enum Stage: Equatable {
        case connecting
        case shuttle
        case application
        case onBoard
        /// Banned by the Sysop or a Co-Sysop: the reasons, and the Contact the Sysop form.
        case banned([Ban])
        case trouble(String)
    }

    @Published private(set) var stage: Stage = .connecting
    @Published private(set) var me: Caller?
    @Published private(set) var myKey: String?
    @Published private(set) var isSysop = false
    @Published private(set) var isValidated = false
    @Published private(set) var isCoSysop = false
    /// Your email is verified by link (amber A-118, EmailVerification.swift).
    @Published private(set) var emailVerified = false
    /// This launch copied your challenges or reps in from the Rep Crew app (RepCrewCopy.swift); Home says so once.
    @Published private(set) var repCrewArrived = false
    private var copyingRepCrew = false
    /// The board's officers and security level table; nil until there's a Sysop.
    @Published private(set) var system: SystemInfo?
    /// Your level: the higher of what you earned and what the Sysop set.
    @Published private(set) var level = 0
    /// Your flags: the survey's and the Sysop's together.
    @Published private(set) var flags: [String] = []
    /// Blueprint 5.6 (SECURITY-AUDIT H4 fix): only the flags the head coach set on your Access record. Survey flags are
    /// written by you, so they place you (groups, levels, content preferences) but never GRANT a command.
    /// REM: Michael 2026-11-26: "Honor system it highest security level and their dad wins any conflict".
    @Published private(set) var grantedFlags: [String] = []
    @Published private(set) var title = ""
    /// Sysop only: View Home As (amber 270, ViewHomeAs.swift). Every level check answers for this level while it's set.
    @Published private(set) var viewAsLevel: Int?
    /// Who you've blocked. Every screen that shows other users hides them.
    @Published private(set) var blocked: Set<String> = [] {
        // REM: merge blueprint 0.7 (D-011), 2026-11-27: one ID per person — the board and the challenges now share Rep
        // REM: Crew's container, so a board key IS the crew key, and blocks can finally filter the shared lists.
        didSet { SharedChallenges.hiddenKeys = hidden }
    }
    /// Today's logon sequence hasn't run yet: it shows before Home.
    @Published private(set) var logonDue = false
    /// The survey filling "New users" when the application was read, so it counts as taken once answered.
    private var newUserSurveyID: UUID?

    /// Block or unblock someone, saved to your private iCloud. A block also ends your follow of them and tells their app
    /// to hide you, so you're dead to each other (his word, 2026-11-02).
    func setBlocked(_ key: String, _ on: Bool) async throws {
        var next = blocked
        if on { next.insert(key) } else { next.remove(key) }
        try await Board.saveBlocks(next.sorted())
        blocked = next
        log(on ? "%UN blocked a crew member" : "%UN unblocked a crew member")
        guard let myKey else { return }
        if on {
            try await Board.unfollow(key, myKey: myKey)
            following[key] = nil
            try await Board.saveHide(key, myKey: myKey)
        } else {
            try await Board.deleteHide(key, myKey: myKey)
        }
    }

    // MARK: Friends engine

    /// Whom you follow, and whether each one's posts show in your personal feed.
    @Published private(set) var following: [String: Bool] = [:]
    /// Who follows you.
    @Published private(set) var followers: Set<String> = []
    /// Who has blocked you. You never see them, and they never see you.
    @Published private(set) var blockedBy: Set<String> = [] { didSet { SharedChallenges.hiddenKeys = hidden } }
    /// Followers you haven't been told about yet ("so and so is following you").
    @Published private(set) var newFollowers: Set<String> = []

    /// Everyone hidden from you: the ones you blocked and the ones who blocked you.
    var hidden: Set<String> { blocked.union(blockedBy) }

    /// Mutual following is a friendship (his word, 2026-11-02).
    func isFriend(_ key: String) -> Bool { following[key] != nil && followers.contains(key) }

    /// May I read this caller's feed? Mine always; a public feed unless hidden; a private feed only as a friend.
    func canSeeFeed(of caller: Caller) -> Bool {
        if caller.id == myKey { return true }
        if hidden.contains(caller.id) { return false }
        return !caller.feedPrivate || isFriend(caller.id)
    }

    private var seenFollowersKey: String { "seenFollowers-\(myKey ?? "")" }

    /// Reads follows and blocks from iCloud. If they can't be read, the board still opens with nothing hidden.
    func loadFriends() async {
        guard let key = myKey else { return }
        if let mine = try? await Board.follows(where: "follower", is: key, myKey: key) {
            following = Dictionary(mine.map { ($0.followee, $0.showInFeed) }, uniquingKeysWith: { a, _ in a })
        }
        if let theirs = try? await Board.follows(where: "followee", is: key, myKey: key) {
            followers = Set(theirs.map(\.follower))
        }
        if let against = try? await Board.hides(where: "blocked", is: key, myKey: key) {
            blockedBy = Set(against.map(\.blocker))
        }
        // REM: blocks made before build 57 have no Hide record yet, so the other side would still see you. Write them now.
        if !blocked.isEmpty, let made = try? await Board.hides(where: "blocker", is: key, myKey: key) {
            for missing in blocked.subtracting(made.map(\.blocked)) { try? await Board.saveHide(missing, myKey: key) }
        }
        let seen = Set(UserDefaults.standard.stringArray(forKey: seenFollowersKey) ?? [])
        newFollowers = followers.subtracting(seen).subtracting(hidden)
    }

    /// I've been told about these followers; stop showing them as new.
    func markFollowersSeen(_ keys: Set<String>) {
        var seen = Set(UserDefaults.standard.stringArray(forKey: seenFollowersKey) ?? [])
        seen.formUnion(keys)
        UserDefaults.standard.set(seen.sorted(), forKey: seenFollowersKey)
        newFollowers.subtract(keys)
    }

    /// Follow someone (their posts show in my feed to start), or stop.
    func setFollowing(_ key: String, _ on: Bool) async throws {
        guard let myKey else { return }
        if on {
            try await Board.saveFollow(key, showInFeed: true, myKey: myKey)
            following[key] = true
            markFollowersSeen([key])
        } else {
            try await Board.unfollow(key, myKey: myKey)
            following[key] = nil
        }
    }

    /// The per-person switch: keep following, but show or hide their posts in my feed.
    func setShowInFeed(_ key: String, _ on: Bool) async throws {
        guard let myKey, following[key] != nil else { return }
        try await Board.saveFollow(key, showInFeed: on, myKey: myKey)
        following[key] = on
    }

    /// REM: Amber 03.008 (LOCKED), his words: "Crew members should only see one unless they opt in for both".
    /// Settings -> Show my real name.
    func setSharesRealName(_ on: Bool) async throws {
        guard let myKey, var caller = me else { return }
        try await Board.saveShareRealName(on, myKey: myKey, realName: caller.realName)
        caller.sharesRealName = on
        me = caller
    }

    /// The real name I may see for someone: mine, the head coach's and the coaches' view is the whole name (they validate
    /// applications); everyone else sees it only when that crew member chose to share it.
    func realName(of caller: Caller) -> String {
        if caller.id == myKey || isSysop || isCoSysop { return sealedNames[caller.id] ?? caller.realName }
        return caller.publicRealName
    }

    // REM: Amber 03.008, Michael Dec 14: "Its a security patch." The whole real name is sealed (LegendProfile.swift) to the owner, the
    // REM: head coach and each coach; the plain realName on the public Caller record is only the share field.
    /// Real names opened from the sealed copies: mine, and everyone's while I am a coach.
    @Published private(set) var sealedNames: [String: String] = [:]

    /// Opens the sealed real names this device is allowed to read (a coach: every caller's; anyone else: only their own).
    func loadSealedNames() async {
        #if !os(tvOS)
        guard let myKey else { return }
        var ids = [myKey]
        if isSysop || isCoSysop, let all = try? await Board.allCallers() { ids = all.map(\.id) + [myKey] }
        let opened = await LegendSeal.openRealNames(ids: Array(Set(ids)))
        if !opened.isEmpty { sealedNames.merge(opened) { _, new in new } }
        #endif
    }

    /// At each launch: this device's own real name goes into the sealed copy first, and only then is an old plain copy cleared
    /// from the public Caller record if sharing is off. My own real name is kept here on this device from the sealed copy.
    func protectMyRealName() async {
        #if !os(tvOS)
        guard let key = myKey, var caller = me else { return }
        let coaches = system?.coSysops ?? []
        let plain = caller.realName
        if !plain.isEmpty {
            guard await LegendSeal.ensureRealName(plain, legendKey: key, coaches: coaches) else { return }
            sealedNames[key] = plain
            if !caller.sharesRealName { try? await Board.clearPlainRealName(myKey: key) }
        } else if let opened = await LegendSeal.openRealNames(ids: [key])[key] {
            caller.realName = opened
            sealedNames[key] = opened
            me = caller
        }
        #endif
    }

    /// Make my feed public or private.
    func setFeedPrivate(_ on: Bool) async throws {
        guard let myKey, var caller = me else { return }
        try await Board.saveFeedPrivate(on, myKey: myKey)
        caller.feedPrivate = on
        me = caller
    }

    /// Settings → Show my email (nil takes it off my page).
    func setPublicEmail(_ email: String?) async throws {
        guard let myKey, var caller = me else { return }
        try await Board.savePublicEmail(email, myKey: myKey)
        caller.publicEmail = email
        me = caller
    }

    /// Settings → FaceTime and iMessage address (nil takes it off the directory).
    func setContactAddress(_ address: String?) async throws {
        guard let myKey, var caller = me else { return }
        try await Board.saveContactAddress(address, myKey: myKey)
        caller.contactAddress = address
        me = caller
    }

    /// Settings → Incognito. Only when the Security Levels rule lets you (can(.incognito)); turning it off always works.
    func setIncognito(_ on: Bool) async throws {
        guard let myKey, var caller = me, !on || can(.incognito) else { return }
        try await Board.saveIncognito(on, myKey: myKey)
        caller.incognito = on
        me = caller
    }

    /// Is this caller shown online now? Not if hidden; not if incognito, unless it's me or I pass See Incognito (Security Levels).
    /// REM: his words, 2026-11-02: "the sysop however sees anyone wether in incognito mode or not" · "co sysops can see
    /// incognito too" · "acs 200 and above or a flag permission can see incognito users".
    func showsOnline(_ caller: Caller) -> Bool {
        if hidden.contains(caller.id) { return false }
        return !caller.incognito || caller.id == myKey || can(.seeIncognito)
    }

    /// Change my handle and real name (edit in place on my profile).
    func rename(handle: String, realName: String) async throws {
        guard let myKey, var caller = me else { return }
        try await Board.saveName(handle: handle, realName: realName, shares: caller.sharesRealName, myKey: myKey)
        caller.handle = handle
        caller.realName = realName
        me = caller
        #if !os(tvOS)
        if await LegendSeal.ensureRealName(realName, legendKey: myKey, coaches: system?.coSysops ?? []) { sealedNames[myKey] = realName }
        #endif
    }

    var table: AccessTable { system?.table ?? .starter }

    /// May you use this command? The Sysop always may; anyone else needs the level and the flags it asks for.
    func can(_ command: Command) -> Bool {
        if isSysop && viewAsLevel == nil { return true }
        if command.isSysopOnly { return false }
        // Blueprint 5.6: a command (Incognito "level 61 or I", See Incognito "level 200 or W", …) opens only on the head
        // coach's flags, so editing your own survey flags can't open one. Content and groups still read all your flags.
        return table.access(command).allows(level: viewAsLevel ?? level, flags: viewAsLevel == nil ? Set(grantedFlags) : [], zip: me?.zip)
    }

    /// Sysop only: try the board at another level (nil stops). Memory only.
    func viewHome(as level: Int?) {
        guard isSysop else { return }
        viewAsLevel = level
        log(level.map { "%UN started viewing as level \($0)" } ?? "%UN stopped viewing as another level")
    }

    /// May you see this piece of content? Same rules as commands; empty = everyone; the Sysop sees everything.
    func passes(_ rule: String?) -> Bool {
        guard let rule, !rule.trimmingCharacters(in: .whitespaces).isEmpty, !isSysop || viewAsLevel != nil else { return true }
        return AccessRule.allows(rule, level: viewAsLevel ?? level, flags: viewAsLevel == nil ? Set(flags) : [], zip: me?.zip)
    }

    /// The Sysop changed the officers or the table: everyone's view of it updates now.
    func systemChanged(_ info: SystemInfo) {
        system = info
        SystemName.shared.set(info.name)
        SystemName.shared.setShuttleText(info.shuttleText)
        SystemName.shared.setTagline(info.tagline)
        SystemName.shared.setSysopName(info.sysopName)
        SystemName.shared.setShuttleBackground(info.menus.background(MenusConfig.shuttle))
        isCoSysop = info.coSysops.contains(myKey ?? "")
    }

    /// Your Sign in with Apple ID, kept on this device so a revoked sign-in can be noticed and cleared.
    /// Signed in with Apple on this device (and Apple hasn't revoked it). GV-102: the Rep Crew client goes straight in.
    var hasSignIn: Bool { appleUserID != nil }

    private var appleUserID: String? {
        get { UserDefaults.standard.string(forKey: "appleUserID") }
        set { UserDefaults.standard.set(newValue, forKey: "appleUserID") }
    }

    /// At a fresh launch: always the Shuttle, where you sign in with Apple to connect.
    /// REM: his words, 2026-11-01: "i thought everytime you opened the legend app it was supposed to go to the shuttle menu
    /// to log in with apple" · "now this is for Legend only for now untill we deploy to the crew app in the future".
    /// Swiping Legend closed signs you off; the next fresh launch is the Shuttle, then Sign in with Apple, then the logon
    /// sequence, then Home. Coming back from the background stays connected (this runs only when Legend starts fresh).
    /// Rep Crew keeps you signed in; this is Legend's alone until he says otherwise.
    func start() async {
        // REM: Apple can revoke the sign-in (Settings → Apple Account → Sign in with Apple). Then the saved ID is cleared.
        if let id = appleUserID, await credentialState(id) != .authorized { appleUserID = nil }
        #if DEBUG
        // REM: TEST-ONLY DOOR (his OK, 2026-11-02 ~21:00: "can you do this tonight"). UI tests launch with
        // -LegendUITest so Sign in with Apple's sheet can't stall an unattended run; the board is still entered with the
        // Mac's real iCloud account (Board.myKey), exactly as after signing in. DEBUG builds only: TestFlight and the App
        // Store are Release builds, where this code doesn't exist.
        if ProcessInfo.processInfo.arguments.contains("-LegendUITest") {
            await enterBoard()
            return
        }
        #endif
        stage = .shuttle
    }

    /// The Shuttle's Sign in with Apple finished.
    func signedIn(_ credential: ASAuthorizationAppleIDCredential) async {
        stage = .connecting
        appleUserID = credential.user
        do {
            try await Board.saveAccount(appleUserID: credential.user, email: credential.email)
            await enterBoard()
        } catch {
            stage = .trouble(Board.explain(error))
        }
    }

    /// Starts enterBoard() in its own task, so the view that asked can be swapped out without cancelling it.
    /// REM: a second ask while one is running is ignored (onAppear can fire twice).
    private var entering = false
    func enterBoardOnce() {
        guard !entering else { return }
        entering = true
        Task { await enterBoard(); entering = false }
    }

    /// Known caller → the board. New caller → the application.
    func enterBoard() async {
        stage = .connecting
        do {
            let key = try await Board.myKey()
            myKey = key
            CallerPictures.shared.myKey = key
            // REM: Amber 03.010 (LOCKED), his words: "i deleted the app from my phone so it must have gotten rid of my repcrew
            // REM: account" · "yes it should be persistent". The account is the Caller record in CloudKit under your iCloud key, so a
            // REM: reinstall must find it again. A lookup that comes back empty is tried twice more (iCloud can answer late right
            // REM: after a clean install). If this iCloud key has a crew account on record (kept in iCloud Keychain, which survives
            // REM: a reinstall) but the lookup still finds none, the application is never shown: it says so and offers Try Again.
            var found = try await Board.caller(key)
            if found == nil {
                for _ in 0..<2 {
                    try? await Task.sleep(for: .seconds(1.5))
                    found = try await Board.caller(key)
                    if found != nil { break }
                }
            }
            if found == nil, AccountMemory.knows(key), !UserDefaults.standard.bool(forKey: StartOverKeys.startingOver) {
                stage = .trouble("Your crew account didn't load. You are not a new member and nothing was reset. Tap Try Again.")
                return
            }
            if let caller = found {
                AccountMemory.remember(key)
                me = caller
                // REM: if the block list can't be read, the board still opens; nobody is hidden until it can.
                blocked = Set((try? await Board.myBlocks()) ?? [])
                await loadFriends()
                try await refreshAccess()
                await protectMyRealName()
                await loadSealedNames()
                if let key = myKey, let system, !system.isOfficer(key) {
                    let access = try await Board.access([key], sysop: system.sysop, myKey: key)
                    if let bans = try await Board.bans(on: [key], info: system, access: access, myKey: key)[key], !bans.isEmpty {
                        stage = .banned(bans)
                        return
                    }
                }
                // REM: amber 249 — the Sysop's Start Over at Next Launch (StartOver.swift): the User Agreement first, then the
                // REM: application, as on a first login. The flag carries it across the Shuttle's sign-in.
                if let key = myKey, let sysop = system?.sysop, await Board.takeStartOver(myKey: key, sysop: sysop) {
                    UserDefaults.standard.set(true, forKey: StartOverKeys.startingOver)
                    UserDefaults.standard.set(0, forKey: UserAgreement.storageKey)
                    log("%UN started over at the head coach's request")
                    stage = .shuttle
                    return
                }
                if UserDefaults.standard.bool(forKey: StartOverKeys.startingOver) {
                    stage = .application
                    return
                }
                stage = .onBoard
                Movements.opened = { [weak self] page in self?.log("%UN opened \(page)") }
                checkLogon()
                // REM: GV-113.2: so your page can show your public challenges (ExercisingNow.swift CrewLink).
                if let key = myKey { Task { await CrewLink.publishMine(boardKey: key) } }
            } else {
                stage = .application
            }
        } catch {
            stage = .trouble(Board.explain(error))
        }
    }

    // MARK: Presence (Last Callers, Online Now)

    private var lastPresence: Date?

    /// Tell the board I'm here. At most once a minute unless it's a new call; never fails the board.
    func touchPresence(logon: Bool = false) {
        guard stage == .onBoard, let key = myKey else { return }
        if !logon, let last = lastPresence, Date().timeIntervalSince(last) < 60 { return }
        lastPresence = Date()
        Task { try? await Board.savePresence(online: true, logon: logon, myKey: key) }
    }

    /// The app left the screen: I'm not on now.
    func leavePresence() {
        guard let key = myKey else { return }
        lastPresence = nil
        Task { try? await Board.savePresence(online: false, myKey: key) }
    }

    /// The board's new user survey, if the Sysop has written one. Empty on a board with no Sysop yet.
    func newUserSurvey() async throws -> Survey {
        guard let key = myKey, let sysop = try await Board.sysopKey(myKey: key) else { return Survey() }
        let library = try await Board.surveyLibrary(sysop: sysop, myKey: key)
        let survey = library.survey(for: Board.newUserUse.key)
        newUserSurveyID = survey.isEmpty ? nil : library.assignments[Board.newUserUse.key]
        return survey
    }

    /// Amber 03.013 (LOCKED): the "What do you enjoy?" survey for the setup screens. The Head Coach's own, when one is put to
    /// that use; otherwise the starter the app ships. Only the Head Coach's survey is kept with the account.
    func enjoySurvey() async -> (id: UUID, survey: Survey, fromLibrary: Bool) {
        if let key = myKey, let sysop = try? await Board.sysopKey(myKey: key),
           let library = try? await Board.surveyLibrary(sysop: sysop, myKey: key),
           let id = library.assignments[Board.enjoyUse.key] {
            let survey = library.survey(for: Board.enjoyUse.key)
            if !survey.isEmpty { return (id, survey, true) }
        }
        return (EnjoySurvey.starterID, EnjoySurvey.starter, false)
    }

    /// The new user application is sent, with the survey's answers and flags. The first caller ever becomes the Sysop.
    func apply(handle: String, realName: String, sharesRealName: Bool = false, survey: SurveyResult = SurveyResult()) async throws {
        guard let key = myKey else { return }
        // REM: a New users survey answered to the end counts as taken, so the same survey set to All users isn't asked again.
        let taken = survey.leftAt == nil && !survey.answers.isEmpty ? [newUserSurveyID?.uuidString].compactMap { $0 } : []
        let caller = Caller(id: key, handle: handle, realName: realName, applied: Date(),
                            flags: survey.flags, answers: survey.answers, surveyLeftAt: survey.leftAt, surveysTaken: taken,
                            sharesRealName: sharesRealName)
        // REM: Amber 03.008: the share switch rides in the flags list with the survey flags; off is the default.
        try await Board.saveCaller(caller)
        #if !os(tvOS)
        // REM: Amber 03.008 security patch: the real name is sealed for the coaches before anything else reads the application.
        // The coaches are not known to this device yet, so the head coach's key and the owner's seal it (readers() adds each coach's).
        _ = await LegendSeal.ensureRealName(realName, legendKey: key, coaches: system?.coSysops ?? [])
        sealedNames[key] = realName
        #endif
        // REM: amber 249 — the application is sent, so starting over is finished.
        UserDefaults.standard.set(false, forKey: StartOverKeys.startingOver)
        _ = try await Board.claimSysop()
        me = caller
        try await refreshAccess()
        // REM: a new user has just been through the application; today's logon sequence starts tomorrow.
        finishLogon()
        log("%UN sent a new crew member application")
        Movements.opened = { [weak self] page in self?.log("%UN opened \(page)") }
        stage = .onBoard
    }

    /// Your ZIP code (5 digits, or 5 + 4), or nil to take it off. Only the first 5 are ever matched.
    func setZip(_ zip: String?, fromLocation: Bool = false) async throws {
        guard var caller = me else { return }
        let had = caller.zip != nil
        caller.zip = zip
        caller.zipVerified = zip != nil && fromLocation
        try await Board.saveCaller(caller, clearingZip: had)
        me = caller
        try? await refreshAccess()
    }

    // MARK: Logon sequence

    private var lastLogonKey: String { "lastLogon-\(myKey ?? "")" }

    /// When this user last finished the logon sequence on this device; nil if never.
    var lastLogon: Date? { UserDefaults.standard.object(forKey: lastLogonKey) as? Date }

    /// Logged on since Legend last started fresh. Kept in memory only, so swiping Legend closed ends the call and the
    /// next fresh launch is a new one, while coming back from the background picks up where you were.
    /// REM: his words, 2026-11-01: "we should make it like my banking app, it logs me off after i swipe the app closed
    /// but not if the app goes to the background" · "i like the fresh app thing" · "yes build the fresh launch logon".
    /// No idle timer (offered, not chosen). Replaces "first open of the day" (his 08:2x ruling, superseded by these).
    private var loggedOnThisLaunch = false

    /// On the board and not logged on since this launch? Then the sequence is due.
    func checkLogon() {
        guard stage == .onBoard, !logonDue, !loggedOnThisLaunch else { return }
        logonDue = true
    }

    /// Logons finished on this device, for Your Stats (Renegade's "times on").
    var logonCount: Int { UserDefaults.standard.integer(forKey: "logonCount-\(myKey ?? "")") }

    func finishLogon() {
        UserDefaults.standard.set(Date(), forKey: lastLogonKey)
        UserDefaults.standard.set(logonCount + 1, forKey: "logonCount-\(myKey ?? "")")
        loggedOnThisLaunch = true
        logonDue = false
        touchPresence(logon: true)
        log("%UN logged on to %BN")
    }

    /// A survey the Sysop picked for the logon sequence, if it's open and this user hasn't taken it.
    func pickedSurvey(_ id: UUID) async throws -> (id: UUID, survey: Survey)? {
        guard let key = myKey, let system else { return nil }
        let library = try await Board.surveyLibrary(sysop: system.sysop, myKey: key)
        guard let saved = library.surveys.first(where: { $0.id == id }), !saved.survey.isEmpty,
              (saved.opens ?? .distantPast) <= Date(), (saved.expires ?? .distantFuture) > Date(),
              !(me?.surveysTaken.contains(id.uuidString) ?? false) else { return nil }
        return (id, saved.survey)
    }

    /// The survey set to All users, if this user hasn't taken it.
    func allUsersSurvey() async throws -> (id: UUID, survey: Survey)? {
        guard let key = myKey, let system else { return nil }
        let library = try await Board.surveyLibrary(sysop: system.sysop, myKey: key)
        guard let id = library.assignments[Board.allUsersUse.key] else { return nil }
        let survey = library.survey(for: Board.allUsersUse.key)
        guard !survey.isEmpty, !(me?.surveysTaken.contains(id.uuidString) ?? false) else { return nil }
        // REM: the same survey left partway as the New users survey waits on Home's "Finish" row instead.
        if me?.surveyLeftAt != nil, library.assignments[Board.newUserUse.key] == id { return nil }
        return (id, survey)
    }

    /// An All users survey's answers join this user's; finished, it's marked taken.
    func recordSurvey(_ result: SurveyResult, id: UUID) async throws {
        guard var caller = me else { return }
        let retaken = Set(result.answers.map(\.question))
        caller.answers = caller.answers.filter { !retaken.contains($0.question) } + result.answers
        caller.flags = SurveyFlag.sorted(Set(caller.flags + result.flags))
        if result.leftAt == nil, !caller.surveysTaken.contains(id.uuidString) { caller.surveysTaken.append(id.uuidString) }
        try await Board.saveCaller(caller)
        me = caller
        log(result.leftAt == nil ? "%UN finished a survey" : "%UN left a survey partway")
        try await refreshAccess()
    }

    /// The rest of a new user survey left with End / Come back later: these answers join the ones already sent,
    /// a question answered again keeps the newer answer, and the flags add up. Left again, the new place is kept.
    func finishSurvey(_ result: SurveyResult) async throws {
        guard var caller = me else { return }
        let retaken = Set(result.answers.map(\.question))
        caller.answers = caller.answers.filter { !retaken.contains($0.question) } + result.answers
        caller.flags = SurveyFlag.sorted(Set(caller.flags + result.flags))
        let hadPlace = caller.surveyLeftAt != nil
        caller.surveyLeftAt = result.leftAt
        try await Board.saveCaller(caller, clearingSurveyPlace: hadPlace)
        me = caller
        try await refreshAccess()
    }

    /// Who's the Sysop, has the Sysop validated you, and what's your level and flags?
    func refreshAccess() async throws {
        guard let key = myKey else { return }
        system = try await Board.systemInfo(myKey: key)
        if let system {
            SystemName.shared.set(system.name)
            SystemName.shared.setShuttleText(system.shuttleText)
            SystemName.shared.setTagline(system.tagline)
            SystemName.shared.setSysopName(system.sysopName)
            SystemName.shared.setShuttleBackground(system.menus.background(MenusConfig.shuttle))
            // REM: if the hero can't be read, the last one this device saw stays up.
            for slot in BoardImageSlot.allCases {
                do {
                    BoardImages.shared.set(slot, try await Board.image(slot, sysop: system.sysop, myKey: key))
                } catch {}
            }
        }
        guard let system else {
            isSysop = false; isCoSysop = false; isValidated = false; level = 0; flags = me?.flags ?? []; grantedFlags = []
            return
        }
        isSysop = system.sysop == key
        isCoSysop = system.coSysops.contains(key)
        CallerPictures.shared.sysop = system.sysop   // amber 258: the Sysop's picture for someone wins
        await Board.loadTakedowns(info: system, myKey: key)
        if isSysop {
            isValidated = true
        } else {
            isValidated = try await Board.validated([key], sysop: system.sysop, myKey: key).contains(key)
        }
        let set = try await Board.access([key], sysop: system.sysop, myKey: key)[key] ?? CallerAccess()
        #if !os(tvOS)
        emailVerified = await EmailVerification.isVerified()
        // His word 2026-11-14: a blacklisted email doesn't count as verified (EmailBlacklist.swift).
        if emailVerified { emailVerified = await EmailBlacklist.checkIn(info: system, myKey: key, handle: me?.handle ?? "") }
        copyRepCrewOnce()
        #endif
        let steps = await EarnedSteps.load([key], myKey: key)   // checklist #52: joined → 16, started → 55
        let earned = Earned.level(applied: me != nil, zipVerified: me?.zipVerified ?? false, emailVerified: emailVerified, sysopValidated: isValidated,
                                  coSysop: isCoSysop, sysop: isSysop, joined: steps.joined.contains(key), led: steps.led.contains(key))
        level = max(earned, set.level)
        flags = SurveyFlag.combined(me?.flags ?? [], set.flags)  // GV-120: a head coach's "-FLAG" turns a survey flag off
        grantedFlags = SurveyFlag.combined([], set.flags)       // Blueprint 5.6: the head coach's flags alone
        FitnessLevel.applySurvey(flags)   // Blueprint 5.3: the survey suggests your level once; you can change it
        title = set.title
        await MemberGroups.shared.refresh(self)   // Legend 202: who joined which group, and member groups
        await RepCrewGroups.shared.refresh()      // Blueprint 1.1: Rep Crew's groups, read-only
        // Checklist #62: who may announce to all crews, and this device's notification for it.
        AllCrews.officers = Set([system.sysop] + system.coSysops)
        await SharedChallenges.subscribeToAllCrews(officers: [system.sysop] + system.coSysops)
    }

    #if !os(tvOS)
    /// Once your email is verified, what you have in the Rep Crew app is copied in, once per person (RepCrewCopy.swift).
    /// REM: his yes, 2026-11-13 19:3x: "after he verified his email and was able to log it it was like he just logged onto
    /// REM: rep crew accountability". Runs on its own task so the board never waits on it; a failed try runs again on the
    /// REM: next refresh.
    private func copyRepCrewOnce() {
        guard emailVerified, !copyingRepCrew else { return }
        copyingRepCrew = true
        Task {
            if let result = await RepCrewCopy.runIfDue(session: self), result.broughtSomething { repCrewArrived = true }
            copyingRepCrew = false
        }
    }
    #endif

    /// Logoff. Your caller record stays on the board; this phone forgets the sign-in.
    /// One Sysop Log line for me ("%UN" is my handle).
    func log(_ template: String) {
        guard let key = myKey, let me else { return }
        Board.log(template, handle: me.handle, myKey: key)
    }

    func logoff() {
        log("%UN logged off")
        // REM: code check 2026-11-02 (#6 FAIL): logging back on in the same launch is a new call, so the logon sequence,
        // the Logons count and Last Callers run again.
        loggedOnThisLaunch = false
        Movements.opened = nil
        leavePresence()
        appleUserID = nil
        me = nil
        viewAsLevel = nil
        repCrewArrived = false
        isSysop = false
        isValidated = false
        isCoSysop = false
        system = nil
        level = 0
        flags = []
        grantedFlags = []
        title = ""
        blocked = []
        following = [:]
        followers = []
        blockedBy = []
        newFollowers = []
        logonDue = false
        stage = .shuttle
    }

    private func credentialState(_ id: String) async -> ASAuthorizationAppleIDProvider.CredentialState {
        await withCheckedContinuation { done in
            ASAuthorizationAppleIDProvider().getCredentialState(forUserID: id) { state, _ in
                done.resume(returning: state)
            }
        }
    }
}


/// REM: Amber 03.010 (LOCKED): remembers, in iCloud Keychain (it survives deleting the app and syncs across your devices),
/// which iCloud keys already have a crew account, so a reinstall is never mistaken for a new member.
enum AccountMemory {
    private static func query(_ key: String) -> [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: "com.legend.crewAccount",
                                kSecAttrAccount as String: key,
                                kSecAttrSynchronizable as String: kCFBooleanTrue as Any]
        #if os(iOS) || os(macOS) || os(tvOS)
        q[kSecUseDataProtectionKeychain as String] = kCFBooleanTrue as Any
        #endif
        return q
    }

    static func knows(_ key: String) -> Bool {
        SecItemCopyMatching(query(key) as CFDictionary, nil) == errSecSuccess
    }

    static func remember(_ key: String) {
        guard !knows(key) else { return }
        var add = query(key)
        add[kSecValueData as String] = Data("1".utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        _ = SecItemAdd(add as CFDictionary, nil)
    }
}
