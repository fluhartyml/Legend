//
//  LegendWatchApp.swift
//  Legend Watch
//
//  "Start Set" on the wrist. The Watch runs a real workout for one set, so Watch measures time and calories, the set
//  lands in Health, and the rings move on their own. Reps go back to the iPhone, which keeps every challenge.
//
//  REM: amber A-236, his yes 2026-11-13 18:5x: Rep Crew's Watch app (2aceda3, f89f02e) comes to Legend. Rep Crew's
//  REM: features merge into Legend, "legend bbs is the tie breaker", so the iPhone side works on Legend's own Challenge /
//  REM: ExerciseGoal / RepEntry (Legend/Challenges/WatchBridge.swift) and the Watch keeps no models of its own.
//  REM: His plan for Rep Crew's, 2026-10-22: "we would never say 'close your rings' or any trade marks". Nothing is
//  REM: invented: time and calories come from the Watch's own workout, reps from what you enter.
//

import SwiftUI

@main
struct LegendWatchApp: App {
    var body: some Scene {
        WindowGroup {
            GoalListView()
        }
    }
}

/// Watch text sizes.
/// REM: his house rule, 18 pt is the floor (Legend/House/AppFont.swift), and "the user's text-size setting wins". Rep Crew's
/// REM: Watch used the system body size; Legend's starts at 18 pt (never smaller than Rep Crew's) and scales with the
/// REM: Watch's text size like the system styles do.
struct WatchText: ViewModifier {
    enum Style { case body, bodyBold, bigNumber }
    let style: Style
    // REM: ⛔ his 11-21 word: "apple human interface guidelines takes precidence" over 18 pt; his "yes fix 1 through 5"
    // REM: 11-28 (HIG survey item 3): the Watch's own text styles, which follow its text-size setting.

    func body(content: Content) -> some View {
        switch style {
        case .body: content.font(.body)
        case .bodyBold: content.font(.body.weight(.semibold))
        case .bigNumber: content.font(.system(.largeTitle, design: .rounded, weight: .bold))
        }
    }
}

extension View {
    func watchText(_ style: WatchText.Style = .body) -> some View { modifier(WatchText(style: style)) }
}
