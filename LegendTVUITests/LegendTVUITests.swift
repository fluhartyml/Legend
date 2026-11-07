//
//  LegendTVUITests.swift
//  LegendTVUITests
//
//  The Apple TV robot: drives Legend with the Siri Remote only (arrows + center press), no eyes, no touch.
//  REM: his report 2026-11-06 on the Apple TV: "when i focus on the sign in with apple and press center button nothing
//  happens, no sign in dialog or anything as if the button is a placeholder". This test focuses the button, presses
//  center, and passes only if Apple's sign-in starts (its sheet takes focus, or Apple answers with a message).
//  It never signs in: the Simulator has no Apple Account, and nothing is saved.

import XCTest

final class LegendTVUITests: XCTestCase {
    func testSignInWithAppleRespondsToCenterPress() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        // Past the User Agreement (already agreed, version 3) so the Shuttle shows; no -LegendUITest, so the
        // Shuttle's real Sign in with Apple is on screen.
        app.launchArguments += ["-agreementVersion", "3"]
        app.launch()

        let button = app.buttons["signInWithApple"]
        XCTAssertTrue(button.waitForExistence(timeout: 20), "No Sign in with Apple button reachable by name on the Shuttle")

        // Move focus to it with the arrows only.
        let remote = XCUIRemote.shared
        for _ in 0..<12 where !button.hasFocus {
            remote.press(.down)
            if !button.hasFocus { remote.press(.up) ; remote.press(.down) }
        }
        XCTAssertTrue(button.hasFocus, "The arrows never reached Sign in with Apple")
        add(XCTAttachment(screenshot: app.screenshot()))

        let textsBefore = app.staticTexts.count
        remote.press(.select)

        // Apple's sheet takes focus away from the button, or Apple answers with a message the Shuttle shows in red.
        let started = NSPredicate { _, _ in !button.exists || !button.hasFocus || app.staticTexts.count != textsBefore }
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: started, object: nil)], timeout: 15)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: NSTemporaryDirectory() + "legend-tv-after-press.png"))
        print("TV-ROBOT after press: buttonExists=\(button.exists) focus=\(button.exists && button.hasFocus) texts \(textsBefore)→\(app.staticTexts.count) tmp=\(NSTemporaryDirectory())")
        XCTAssertEqual(result, .completed, "Center press on Sign in with Apple did nothing")
    }
}
