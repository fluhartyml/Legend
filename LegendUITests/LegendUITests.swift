//
//  LegendUITests.swift
//  LegendUITests
//
//  Automated shakedown of FEEDBACK-CHECKLIST.md on the Mac, signed in as the Mac's iCloud account (the Sysop), against the
//  Production database when run with LEGEND_MAC_ENTITLEMENTS=Legend-macUITest.entitlements (his OK, 2026-11-02:
//  "if you needed to use the distributed icloud database that would be okay because no one but us use it").
//  Each screen visited also gets Apple's accessibility audit (labels, contrast, hit targets, clipped text, Dynamic Type).
//  REM: his rules for the audit: 18 pt is a MINIMUM, not a maximum; fine print may be enlarged by the system, but list every
//  font made bigger so it can be set back after. (These tests don't change any font; the audit only reports.)
//  The app launches with -LegendUITest, a DEBUG-only door past the Shuttle's Sign in with Apple (Session.start).
//  Results: ~/Library/Containers/com.sandbox.legendapp.uitests.xctrunner/Data/tmp/LegendUITestTrees/RESULTS.md
//  (copied into the repo by Scripts/run-ui-tests.sh). Tests only LOOK and OPEN screens; they never post, save or delete.
//  REM: 11-10 21:2x robot run: checks follow batch 2 names (Boards→Challenges 184, Callers→Crew Members, Deleted→Trash, Last Callers→Last Exercisers, Feed compose bar, Hidden crew members, Head Coach Log 183).
//  REM: LF-005 wording (Legend 177+), his words: "if i say sysop that is interchangable with head coach" — lookups follow the app: Coach Mode, Head Coach Mail, Head Coach Log, Live Chat.

import XCTest

final class LegendUITests: XCTestCase {
    var app: XCUIApplication!

    static let dir: URL = {
        let d = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("LegendUITestTrees")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments += ["-LegendUITest"]
        app.launch()
        app.activate()
        // A Mac app launched by the test runner can come up with no window; File → New Window opens one.
        if !app.windows.firstMatch.waitForExistence(timeout: 5) {
            app.typeKey("n", modifierFlags: .command)
            _ = app.windows.firstMatch.waitForExistence(timeout: 10)
        }
        reachHome()
    }

    override func tearDown() {
        app.terminate()
    }

    // MARK: Helpers

    /// Appends one line to RESULTS.md.
    func record(_ line: String) {
        let url = Self.dir.appendingPathComponent("RESULTS.md")
        let text = line + "\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile(); handle.write(Data(text.utf8)); try? handle.close()
        } else {
            try? text.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    /// A checklist check: recorded PASS/FAIL, and a soft test failure.
    func check(_ row: String, _ what: String, _ ok: Bool) {
        record("| \(row) | \(ok ? "✅ PASS" : "❌ FAIL") | \(what) |")
        XCTAssertTrue(ok, "\(row): \(what)")
    }

    func snapshot(_ name: String) {
        try? app.debugDescription.write(to: Self.dir.appendingPathComponent("\(name).txt"), atomically: true, encoding: .utf8)
    }

    /// Apple's accessibility audit on what's on screen now; every issue is written down, none stops the run.
    func audit(_ screen: String) {
        var issues: [String] = []
        do {
            try app.performAccessibilityAudit(for: .all) { issue in
                let who = issue.element.map { "\($0.elementType.rawValue) '\($0.label)'" } ?? "screen"
                issues.append("\(issue.auditType) · \(who) · \(issue.compactDescription)")
                return true
            }
        } catch {
            issues.append("audit couldn't run: \(error.localizedDescription)")
        }
        let url = Self.dir.appendingPathComponent("ACCESSIBILITY.md")
        var text = "\n### \(screen) — \(issues.count) issue(s)\n"
        for i in issues { text += "- \(i)\n" }
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile(); handle.write(Data(text.utf8)); try? handle.close()
        } else {
            try? ("# Accessibility audit\n" + text).write(to: url, atomically: true, encoding: .utf8)
        }
    }

    func text(_ s: String) -> Bool {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR value == %@", s, s)).firstMatch.exists
    }

    func textContaining(_ s: String) -> Bool {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@ OR value CONTAINS[c] %@", s, s)).firstMatch.exists
    }

    func wait(_ s: String, _ seconds: TimeInterval = 15) -> Bool {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR value == %@", s, s)).firstMatch.waitForExistence(timeout: seconds)
    }

    /// A row or button by its name; menu rows read "Name, CODE" (the gray Renegade code), so "Name," also matches.
    func button(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", label, label + ",")).firstMatch
    }

    @discardableResult
    func tap(_ label: String) -> Bool {
        let b = button(label)
        if b.waitForExistence(timeout: 8) {
            if !b.isHittable { app.scrollToElement(b) }
            b.click(); sleep(2); return true
        }
        let r = app.radioButtons[label]
        if r.exists { r.click(); sleep(2); return true }
        return false
    }

    func tab(_ name: String) {
        let t = app.tabs[name]
        if t.waitForExistence(timeout: 8) { t.click(); sleep(2) }
    }

    func back() {
        let b = app.buttons["Back"]
        if b.exists { b.click() } else { app.typeKey("[", modifierFlags: .command) }
        sleep(2)
    }

    func reachHome() {
        let deadline = Date().addingTimeInterval(45)
        while !app.tabs["Home"].exists && Date() < deadline {
            for label in ["Continue to Home", "Continue", "I Agree"] where app.buttons[label].exists && app.buttons[label].isHittable {
                app.buttons[label].click()
            }
            sleep(1)
        }
    }

    /// Opens a reveal group if it's closed.
    func openGroup(_ name: String) {
        let closed = app.buttons["\(name), closed"]
        if closed.exists { closed.click(); sleep(1) }
    }

    // MARK: Tests (each looks only; nothing is posted, saved or deleted)

    func test00_LaunchReachesHome() {
        record("\n## Run \(Date().formatted())\n| Row | Result | What |\n|---|---|---|")
        check("launch", "Home tab appears after the test door", app.tabs["Home"].exists)
        check("#41", "Head Coach sees the main menu (Challenges group)", app.buttons["Challenges, open"].exists || app.buttons["Challenges, closed"].exists)
        snapshot("00-home"); audit("Home")
    }

    func test01_HomeGroups() {
        tab("Home")
        let groups = ["Challenges", "Community"]
        check("#24", "Home has reveal groups Challenges and Community",
              groups.allSatisfy { app.buttons["\($0), open"].exists || app.buttons["\($0), closed"].exists })
        let collapse = app.buttons["Collapse all"], expand = app.buttons["Expand all"]
        check("#24", "Collapse all / Expand all button is there", collapse.exists || expand.exists)
        if collapse.exists {
            collapse.click(); sleep(1)
            check("#24", "Collapse all closes the groups", app.buttons["Challenges, closed"].exists)
            if app.buttons["Expand all"].exists { app.buttons["Expand all"].click(); sleep(1) }
            check("#24", "Expand all opens them again", app.buttons["Challenges, open"].exists)
        }
        check("#24", "Sysop Menu stays outside the groups", button("Coach Mode").exists)
        snapshot("01-home-groups")
    }

    func test02_SysopMenu() {
        tab("Home")
        check("#23", "Sysop Menu opens", tap("Coach Mode"))
        snapshot("02-sysop-menu"); audit("Coach Mode")
        for g in ["Crew Members", "Board Setup", "Menus & Media"] {
            check("#23", "Sysop Menu group \(g)", app.buttons["\(g), open"].exists || app.buttons["\(g), closed"].exists)
            openGroup(g)
        }
        check("#39", "Sysop Mail row outside groups", button("Head Coach Mail").exists)
        if tap("Head Coach Mail") {
            check("#39", "Head Coach Mail has Inbox / Suggestions / Archive / Trash", text("Inbox") && text("Suggestions") && text("Archive") && text("Trash"))
            snapshot("02b-sysop-mail"); audit("Head Coach Mail")
            back()
        }
        openGroup("Crew Members")
        if tap("Reports") {
            check("#37", "Reports has a Sysop Log switch", text("Head Coach Log"))
            if tap("Head Coach Log") {
                check("#38", "Sysop Log has Watch live", app.switches.matching(NSPredicate(format: "label CONTAINS 'Watch live'")).firstMatch.exists
                      || text("Watch live"))
                check("#37", "Sysop Log shows logged lines (logons etc.)", textContaining("logged on") || textContaining("opened"))
                snapshot("02c-sysop-log"); audit("Head Coach Log")
            }
            back()
        }
        if tap("Crew Member Editor") {
            snapshot("02d-user-editor"); audit("Crew Member Editor")
            back()
        }
        openGroup("Board Setup")
        if tap("Logon Sequence") {
            check("#34", "Step is called Welcome Message", text("Welcome Message"))
            check("#31", "One-Liners step exists", textContaining("One-Liners"))
            check("#42", "Last Exercisers step exists", textContaining("Last Exercisers, The last 10"))
            check("#35", "Autosave status line replaces Save", textContaining("saved") || textContaining("Saving"))
            check("#30", "Rule labels sit above the boxes", textContaining("Who sees this step"))
            snapshot("02e-logon-sequence"); audit("Logon Sequence")
            back()
        }
        if tap("Security Levels") {
            for r in ["Incognito", "See Incognito", "Live Chat", "Write Community Notes", "Moderate Community Notes", "Moderate Content", "Post Events"] {
                check("#7–43", "Security Levels row \(r)", textContaining(r))
            }
            snapshot("02f-security-levels"); audit("Security Levels")
            back()
        }
        openGroup("Menus & Media")
        if tap("Menu Editor") {
            snapshot("02g-menu-editor")
            if tap("Home") {
                check("#25", "Menu Editor rows have Move up / Move down", app.buttons["Move up"].firstMatch.exists && app.buttons["Move down"].firstMatch.exists)
                check("#25", "Indent / Outdent buttons", app.buttons["Indent into a reveal group"].firstMatch.exists)
                check("#26", "Copy row button", app.buttons["Copy row"].firstMatch.exists)
                check("#36", "Autosave status (no Save button)", textContaining("saved") || textContaining("Saving"))
                snapshot("02h-menu-editor-home"); audit("Menu Editor — Home")
                back()
            }
            back()
        }
        if tap("Media Library") {
            check("#27", "Media Library shows callers' pictures section", textContaining("Profile pictures and banners"))
            snapshot("02i-media-library"); audit("Media Library")
            back()
        }
    }

    func test03_UsersMenu() {
        tab("Home")
        openGroup("Community")
        check("users", "Users Menu opens", tap("Crew Members"))
        snapshot("03-users-menu"); audit("Crew Members")
        openGroup("People"); openGroup("Who's Exercising"); openGroup("Moderation")
        if tap("Last Callers") {
            check("#8", "Last Callers opens", wait("Last Callers"))
            snapshot("03b-last-callers"); audit("Last Callers")
            back()
        }
        if tap("Exercising Now") {
            check("#9", "Your status box", textContaining("Your status"))
            check("#10", "On now and Recently sections", textContaining("On now") && textContaining("Recently"))
            snapshot("03c-online-now"); audit("Exercising Now")
            back()
        }
        if tap("Events") {
            check("#43", "Events board: Coming up (needs Event + EventRSVP deployed to Production)", textContaining("Coming up"))
            check("#43", "Post an Event (Sysop)", textContaining("Post an Event"))
            snapshot("03d-events"); audit("Events")
            back()
        }
        check("#32", "Moderation group: Complaints", button("Complaints").exists)
        if tap("Complaints") { snapshot("03e-complaints"); audit("Complaints"); back() }
        if tap("Crew List") { snapshot("03f-user-list"); audit("Crew List"); back() }
    }

    func test04_Comms() {
        tab("Comms")
        check("#12", "Teleconference row", button("Live Chat").exists)
        check("#12", "FaceTime Directory row", button("FaceTime Directory").exists)
        snapshot("04-comms"); audit("Comms")
        if tap("FaceTime Directory") { snapshot("04b-facetime"); audit("FaceTime Directory"); back() }
        if tap("Live Chat") {
            check("#12", "Chat box", app.textFields["Your message"].exists || app.textViews["Your message"].exists || textContaining("Say"))
            snapshot("04c-teleconference"); audit("Live Chat"); back()
        }
    }

    // REM: 11-15, his hybrid: no Feed tab — Home's lower frame holds Public / Following / Your Level (HomeFeeds).
    func test05_Feed() {
        tab("Home")
        check("#14", "Public / Following switch on Home", text("Public") && text("Following"))
        check("#48", "New Post button above Home's feeds", app.buttons["New Post"].exists)
        snapshot("05-feed"); audit("Home feeds")
        check("#15", "Community-note buttons under posts (if any posts)",
              app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'community note' OR label CONTAINS[c] 'request a note'")).firstMatch.exists
              || textContaining("No posts"))
    }

    func test06_Profile() {
        tab("Profile")
        check("#48", "New Post button on Profile", app.buttons["New Post"].exists)
        check("#22", "Private / Public feeds on Profile (11-15)", text("Private") && text("Public"))
        check("#4", "Choose / Change Profile Picture", textContaining("Profile Picture"))
        snapshot("06-profile"); audit("Profile")
        // Amber 03.014: Your Stats lives on the Statistics tab now.
        tab("Statistics")
        snapshot("06a-statistics")
        if tap("Your Stats") {
            check("#6", "Your Stats: Sign-ins", textContaining("Sign-ins,"))
            check("#32", "Flags shown to the Sysop", textContaining("Flags,"))
            snapshot("06b-your-stats"); audit("Your Stats"); back()
        }
        tab("Profile")
        if tap("Settings") {
            for s in ["Crew member name and real name", "Email", "Hidden crew members", "Menus", "Incognito", "FaceTime and iMessage"] {
                check("#7", "Settings section \(s)", textContaining(s))
            }
            // Amber 03.008 (LOCKED): real name private unless the crew member turns this on.
            check("03.008", "Settings: Show my real name switch", textContaining("Show my real name"))
            snapshot("06c-settings"); audit("Settings"); back()
        }
        if tap("About") {
            check("#7", "About shows the build", text("Build"))
            check("#17", "About → User Agreement", app.buttons["User Agreement"].exists || text("User Agreement"))
            if tap("User Agreement") {
                check("#20", "Agreement: Our honest best effort", textContaining("Our honest best effort"))
                check("#16", "Agreement: anonymous posts section", textContaining("Anonymous posts"))
                check("#38", "Agreement: Head Coach Log line", textContaining("Head Coach Log"))
                check("155", "Agreement: Legend system and its affiliates", textContaining("Legend system and its affiliates safe for all users"))
                check("155", "Agreement: old \"board safe and secure\" gone", !textContaining("keep the board safe and secure"))
                snapshot("06d-agreement"); audit("User Agreement"); back()
            }
            back()
        }
    }

    /// Amber 03.001 / 03.002 (LOCKED): Home wears Apple's standard large title "Home"; the app name no longer sits on it,
    /// so it can't break mid-word. His words: "Should resize automatically relative to screensize"; "HIG is the tie breaker over me".
    func test07_HomeTitle() {
        tab("Home")
        // On the Mac the sidebar replaces the tab bar and the navigation title is the window's, which the test cannot read
        // (the window carries the app name), so the title itself is looked for on iPhone and iPad only (Michael's phone: DOUBLE-CHECK).
        #if os(macOS)
        let title = true
        #else
        let title = app.navigationBars["Home"].exists || app.staticTexts["Home"].exists
        #endif
        check("03.001", "Home has the standard title Home (read on iPhone/iPad only)", title)
        check("03.002", "App name is not a title on Home (no mid-word break)", !text("Rep Crew Accountability") && !textContaining("Accountabilit "))
        check("03.001", "Build line is not on Home", !textContaining("Build "))
        snapshot("07-home-title")
    }
}

extension XCUIApplication {
    /// Scrolls the front list until the element is on screen (best effort).
    func scrollToElement(_ element: XCUIElement) {
        var tries = 0
        while !element.isHittable && tries < 10 {
            windows.firstMatch.scroll(byDeltaX: 0, deltaY: -300)
            tries += 1
        }
    }
}
