//
//  OtherBoards.swift
//  Legend
//
//  Other Boards: the dialing directory. This board, plus other apps' boards, opened by handing off to their app.
//  REM: his words, 2026-11-01: "build the board switcher is that in the shuttle menu?" · "there are twom smitty's is the
//  other" · "build the hand-off switcher". Rep Crew keeps its own container and data; Legend never reads it, it only
//  opens the Rep Crew app (repcrew://, a bare link Rep Crew's invite reader ignores, so it simply opens).
//  REM: shipped text names nobody (his rule), so the entry is "Rep Crew", not whose crew it is.

import SwiftUI

struct OtherBoard: Identifiable {
    let id: String
    let name: String
    let detail: String
    let icon: String
    let link: URL
}

enum OtherBoards {
    static let all: [OtherBoard] = [
        OtherBoard(id: "repcrew", name: "Rep Crew", detail: "Daily rep challenges with your crew. Opens the Rep Crew app.",
                   icon: "figure.strengthtraining.traditional", link: URL(string: "repcrew://")!),
    ]
}

/// The list itself: this board first, then each other board. Used on the Shuttle and on Home → Network.
struct OtherBoardsSection: View {
    @ObservedObject private var systemName = SystemName.shared
    @Environment(\.openURL) private var openURL
    @State private var problem: String?

    var body: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: "house.fill").frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(systemName.name).font(AppFont.bodyBold)
                    Text("You're connected here.").font(AppFont.body).foregroundStyle(.secondary)
                }
            }
            ForEach(OtherBoards.all) { board in
                Button {
                    problem = nil
                    openURL(board.link) { opened in
                        // REM: not installed (or no such app on this kind of device, like a Mac): say so, don't fail silently.
                        if !opened { problem = "\(board.name) isn't on this device." }
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: board.icon).frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(board.name).font(AppFont.bodyBold)
                            Text(board.detail).font(AppFont.body).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.forward.app").foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
        } header: {
            Text("Other Systems").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
        }
    }
}

/// The Shuttle's Other Boards sheet.
struct OtherBoardsScreen: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            MenuFrame(page: "Other Systems") {
                OtherBoardsSection()
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.font(AppFont.bodyBold)
                }
            }
        }
    }
}
