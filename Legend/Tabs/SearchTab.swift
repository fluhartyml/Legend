//
//  SearchTab.swift
//  Legend
//
//  The round Search button beside the tab bar: find anyone on the board by handle or real name, and open their page.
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

/// iPhone/iPad: Search as a magnifying glass at the top of each of the five tabs (RootTabs.swift says why). Elsewhere
/// it adds nothing — Mac and Apple TV keep the Search tab.
struct SearchButton: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        content.toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink { SearchTab() } label: { Label("Search", systemImage: "magnifyingglass") }
            }
        }
        #else
        content
        #endif
    }
}

struct SearchTab: View {
    @EnvironmentObject private var session: Session
    @State private var query = ""
    @State private var callers: [Caller] = []
    @State private var loaded = false
    @State private var problem: String?

    /// Blocked both ways stays hidden here too (his word, 2026-11-02: "dead to me").
    private var matches: [Caller] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = callers.filter { !session.hidden.contains($0.id) }
        guard !text.isEmpty else { return [] }
        return visible.filter { $0.handle.localizedCaseInsensitiveContains(text) || $0.realName.localizedCaseInsensitiveContains(text) }
    }

    var body: some View {
        MenuFrame(page: "Search") {
            Section {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Label("Type a crew member name or a real name to find someone in the crew.", systemImage: "magnifyingglass")
                        .font(AppFont.body).foregroundStyle(.secondary)
                } else if loaded && matches.isEmpty {
                    Label("No one matches “\(query)”.", systemImage: "person.fill.questionmark")
                        .font(AppFont.body).foregroundStyle(.secondary)
                }
                ForEach(matches) { caller in
                    NavigationLink { UserCard(caller: caller) } label: {
                        HStack(spacing: 12) {
                            CallerAvatar(key: caller.id)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(caller.id == session.myKey ? "\(caller.handle) (you)" : caller.handle).font(AppFont.bodyBold)
                                if !caller.realName.isEmpty {
                                    Text(caller.realName).font(AppFont.body).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            if let problem {
                Section { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            }
        }
        .searchable(text: $query, prompt: "Crew member name or real name")
        .task { if !loaded { await load() } }
        .refreshable { await load() }
    }

    private func load() async {
        do {
            callers = try await Board.allCallers().sorted { $0.handle.localizedCompare($1.handle) == .orderedAscending }
            problem = nil
        } catch {
            problem = Board.explain(error)
        }
        loaded = true
    }
}
