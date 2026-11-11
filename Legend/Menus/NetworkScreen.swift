//
//  NetworkScreen.swift
//  Legend
//
//  Home → Network: every Legend board on the linchpin, and (for the Sysop) putting this board on it or taking it off.
//  REM: his words, 2026-11-01: "use my sandbox as a linch pin to connect everyone with" · "build the linchpin".
//  Piece 1 of the linchpin: the directory. Net mail and echo conferences come in later builds.
//  REM: his word, 2026-11-01: "maybe we should call them Legend Affiliate and not refer to them as 'board' because
//  that is 70's this is the 20's maybe 'system'" · "yes change it everywhere". On screen it's "system" and the list
//  is "Legend Affiliates". Code names and stored keys (NetworkBoard, kind "board", LinkSide .board) stay: they're
//  deployed in CloudKit and can't be renamed there.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

struct NetworkScreen: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var systemName = SystemName.shared
    @State private var boards: [Linchpin.NetworkBoard] = []
    @State private var loading = true
    @State private var working = false
    @State private var problem: String?

    private var myBoardID: String? { session.system.map { Linchpin.boardID(sysop: $0.sysop) } }
    private var listed: Bool { boards.contains { $0.id == myBoardID } }

    var body: some View {
        MenuFrame(page: "Network") {
            Section {
                if loading {
                    ProgressView()
                } else {
                    Text(listed ? "\(systemName.name) is on the network." : "\(systemName.name) isn't on the network.")
                        .font(AppFont.bodyBold)
                    if session.isSysop {
                        Button {
                            Task { await toggle() }
                        } label: {
                            HStack {
                                Text(listed ? "Take This System Off the Network" : "Put This System on the Network")
                                    .font(AppFont.bodyBold)
                                    .foregroundStyle(listed ? .red : .accentColor)
                                Spacer()
                                if working { ProgressView() }
                            }
                        }
                        .disabled(working)
                    }
                }
            } header: {
                Text("This System").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                if session.isSysop {
                    Text("Every Legend system can see the Legend Affiliates list. It shows your system's name, tagline and your crew member name, nothing else.")
                        .font(AppFont.body).foregroundStyle(.primary)
                }
            }

            Section {
                if !loading && boards.isEmpty && problem == nil {
                    EmptyLine("No Legend Affiliates yet.", icon: "network")
                }
                ForEach(boards) { board in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(board.name.isEmpty ? "Unnamed system" : board.name).font(AppFont.bodyBold)
                            if board.id == myBoardID {
                                Text("This system").font(AppFont.body).foregroundStyle(.secondary)
                            }
                        }
                        if !board.tagline.isEmpty { Text(board.tagline).font(AppFont.body) }
                        if !board.sysopHandle.isEmpty {
                            Text("Head Coach: \(board.sysopHandle)").font(AppFont.body).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Legend Affiliates").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            }
            // REM: signed-in users rarely see the Shuttle, so the same Other Boards list sits here too.
            OtherBoardsSection()
        }
        .refreshable { await load() }
        .task { if loading { await load() } }
    }

    private func load() async {
        problem = nil
        do {
            boards = try await Linchpin.boards()
            // REM: a listed board's entry follows System Info: when the Sysop opens Network, a new name or tagline goes out.
            if session.isSysop, listed, let system = session.system,
               let mine = boards.first(where: { $0.id == myBoardID }),
               mine.name != system.name || mine.tagline != system.tagline || mine.sysopHandle != (session.me?.handle ?? "") {
                try await Linchpin.list(sysop: system.sysop, name: system.name, tagline: system.tagline,
                                        sysopHandle: session.me?.handle ?? "")
                boards = try await Linchpin.boards()
            }
        } catch {
            problem = Board.explain(error)
        }
        loading = false
    }

    private func toggle() async {
        guard let system = session.system else { return }
        working = true
        problem = nil
        do {
            if listed {
                try await Linchpin.unlist(sysop: system.sysop)
            } else {
                try await Linchpin.list(sysop: system.sysop, name: system.name, tagline: system.tagline,
                                        sysopHandle: session.me?.handle ?? "")
            }
            boards = try await Linchpin.boards()
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }
}
