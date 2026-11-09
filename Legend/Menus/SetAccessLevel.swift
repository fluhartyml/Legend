//
//  SetAccessLevel.swift
//  Legend
//
//  Levels snap to the ranges in the security level table (amber 263).
//  REM: amber 263, from Rep Crew (a684369, 8126717), his word 2026-11-08: Rep Crew's features merge into Legend ("legend
//  REM: bbs is the tie breaker"). Rep Crew: the level arrows jump to the start of each range, a number box sets any level,
//  REM: and the head coach long-presses a person → Set Access Level to pick a range. In Legend: the Sysop's arrows sit by
//  REM: the User Editor's level box, and long-press (right-click on a Mac) a person in the User Editor or User List.
//  REM: Claude's call by the tie breaker: the ranges offered stop below 250. In Rep Crew, 250+ made someone a coach; in
//  REM: Legend, Co-Sysop is its own switch in the User Editor (and 255 is the Sysop alone), so the level never makes one.
//  REM: The number box still takes any level 0–255, as before. Flags and title are kept.

import SwiftUI

extension AccessTable {
    /// The ranges the Sysop can snap a caller to: everything below Co-Sysop.
    var settableBands: [AccessBand] { bands.filter { $0.low < Earned.coSysop }.sorted { $0.low < $1.low } }

    /// The start of the next range up (or down) from this level, or nil at the end.
    func snap(from level: Int, up: Bool) -> Int? {
        let starts = settableBands.map(\.low)
        return up ? starts.first { $0 > level } : starts.last { $0 < level }
    }
}

extension Board {
    /// Sysop only: set someone's level, keeping the flags, title and pardon the Sysop already set.
    static func setLevel(_ level: Int, for key: String, sysop: String, myKey: String) async throws -> CallerAccess {
        var access = try await Board.access([key], sysop: sysop, myKey: myKey)[key] ?? CallerAccess()
        access.level = level
        try await saveAccess(access, for: key)
        return access
    }
}

/// Long-press (right-click on a Mac) a person → Set Access Level, for the Sysop. Anyone else gets nothing added.
struct SetAccessLevelMenu: ViewModifier {
    @EnvironmentObject private var session: Session
    let key: String
    let handle: String
    var onSet: (CallerAccess) -> Void = { _ in }

    func body(content: Content) -> some View {
        if session.isSysop, key != session.system?.sysop, let me = session.myKey, let sysop = session.system?.sysop {
            content.contextMenu {
                Section("Set Access Level for \(handle)") {
                    ForEach(session.table.settableBands, id: \.low) { band in
                        Button("\(band.name) · \(band.low)") {
                            Task {
                                guard let access = try? await Board.setLevel(band.low, for: key, sysop: sysop, myKey: me) else { return }
                                session.log("%UN set \(handle) to level \(band.low)")
                                onSet(access)
                            }
                        }
                    }
                }
                // REM: amber 249 — beside Set Access Level, as in Rep Crew (StartOver.swift).
                Section { StartOverButton(key: key, handle: handle) }
            }
        } else {
            content
        }
    }
}

extension View {
    func setAccessLevelMenu(key: String, handle: String, onSet: @escaping (CallerAccess) -> Void = { _ in }) -> some View {
        modifier(SetAccessLevelMenu(key: key, handle: handle, onSet: onSet))
    }
}

/// The arrows beside the User Editor's level box: down or up to the start of the next range.
struct LevelSnapArrows: View {
    @EnvironmentObject private var session: Session
    @Binding var levelText: String

    private var level: Int { Int(levelText) ?? 0 }

    var body: some View {
        HStack(spacing: 16) {
            Button { jump(up: false) } label: {
                Label("Previous Range", systemImage: "chevron.down.circle").font(AppFont.bodyBold)
            }
            .disabled(session.table.snap(from: level, up: false) == nil)
            .accessibilityIdentifier("levelRangeDown")
            Button { jump(up: true) } label: {
                Label("Next Range", systemImage: "chevron.up.circle").font(AppFont.bodyBold)
            }
            .disabled(session.table.snap(from: level, up: true) == nil)
            .accessibilityIdentifier("levelRangeUp")
        }
        .buttonStyle(.borderless)
        Text("\(level) · \(session.table.name(for: level))").font(AppFont.body).foregroundStyle(.secondary)
    }

    private func jump(up: Bool) {
        guard let next = session.table.snap(from: level, up: up) else { return }
        levelText = next == 0 ? "" : String(next)
    }
}
