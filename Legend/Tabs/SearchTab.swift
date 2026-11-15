//
//  SearchTab.swift
//  Legend
//
//  Mac and Apple TV: the Search tab, which is Spotlight search (SpotlightSearch.swift).
//  ⚠️ 2026-11-15: the REM below did not hold on his iPhone — iOS counted the search tab as a sixth and made "More"
//  (Legend 216 TestFlight). iPhone/iPad now open search from a magnifying glass on each tab (SearchButton).
//
//  REM: amber 006 / 006.1, his word 2026-11-06: "all three apps" — a floating tab bar "with a separate round button beside
//  REM: it for the main action (+ or search)" (Daylio IMG_0794, FilmNoir IMG_0798), never a "More" tab.
//  REM: Claude's call by the merge ruling 2026-11-08 ("legend bbs is the tie breaker"): Legend keeps its five tabs (his word
//  REM: 2026-10-29/30: the five tabs ARE the BBS main menu). Since iOS 26 the tab bar floats on its own, and a tab with the
//  REM: search role becomes the separate round button beside it — Apple's way, so no custom bar. Five tabs never make a
//  REM: "More" tab. Search is the main action that fits a board (New Challenge stays on the Challenges screen).
//
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

/// Mac and Apple TV: the Search tab is Spotlight search (SpotlightSearch.swift). iPhone/iPad open the same search from
/// the magnifying glass at the top of each tab instead.
/// REM: 11-15, his Spotlight idea: finding members by name (what this tab did) is now the People group of that search.
struct SearchTab: View {
    var body: some View { SpotlightSearch() }
}
