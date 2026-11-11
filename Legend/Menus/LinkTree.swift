//
//  LinkTree.swift
//  Legend
//
//  Home → Link Tree Menu. The board is the trunk (the Sysop's links); every user grows two branches of their own:
//  Public, which can be shared outside the board, and Board, which only the board's users see.
//  REM: his words, 2026-11-01: "i want a link tree to be the same weight as message bses or file base menu" · "the trunk
//  of the tree is legen app and branches are the users and everyone can contribute to the tree" · "each person can give
//  a public link to their own branch in one link or the entire tree in another link" · "each user gets two branchs one
//  branch is public outside of the board and the other is private within the boards users and if its private private
//  then the user doesnt post to the link tree" · "yes build the link tree".
//  REM: Legend has no web page yet, so sharing sends the links themselves as text: they open for anyone, with or
//  without Legend. Only Public branches and the trunk are ever shared; a Board branch never leaves the board.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

typealias LinkItem = Board.LinkItem
typealias BranchSide = Board.BranchSide

struct LinkTreeMenu: View {
    @EnvironmentObject private var session: Session
    @State private var tree: [Board.LinkBranch] = []
    @State private var loading = true
    @State private var problem: String?

    private var trunk: Board.LinkBranch? { tree.first { $0.side == .trunk } }

    /// Everyone with links, me first, then by handle; blocked users left out.
    private var owners: [(key: String, handle: String)] {
        var seen: [String: String] = [:]
        for branch in tree where branch.side != .trunk && !branch.links.isEmpty && !session.hidden.contains(branch.owner) {
            seen[branch.owner] = branch.handle
        }
        return seen.map { (key: $0.key, handle: $0.value) }
            .sorted { a, b in
                if a.key == session.myKey { return true }
                if b.key == session.myKey { return false }
                return a.handle.localizedCaseInsensitiveCompare(b.handle) == .orderedAscending
            }
    }

    var body: some View {
        MenuFrame(page: "Link Tree Menu", glyph: "link") {
            Section {
                NavigationLink { MyBranchesEditor(tree: tree) { await load() } } label: {
                    MenuRow(title: "My Branches", icon: "leaf.fill")
                }
                if session.isSysop {
                    NavigationLink { BranchEditor(side: .trunk, start: trunk?.links ?? []) { await load() } } label: {
                        MenuRow(title: "Edit the Trunk", icon: "tree.fill")
                    }
                }
                #if !os(tvOS)
                ShareLink(item: shareText()) {
                    MenuRow(title: "Share the Whole Tree", icon: "square.and.arrow.up")
                }
                .disabled(loading)
                #endif
            } footer: {
                Text("Sharing sends the trunk and everyone's Public branch. System branches stay on \(Client.place).")
                    .font(AppFont.body).foregroundStyle(.primary)
            }

            if loading {
                Section { ProgressView() }
            } else {
                Section {
                    if let trunk, !trunk.links.isEmpty {
                        LinkRows(links: trunk.links)
                    } else {
                        Text("The head coach hasn't added any links yet.").font(AppFont.body).foregroundStyle(.secondary)
                    }
                } header: {
                    heading("Trunk · \(SystemName.shared.name)")
                }
                Section {
                    if owners.isEmpty {
                        EmptyLine("No branches yet. Add yours under My Branches.", icon: "link")
                    }
                    ForEach(owners, id: \.key) { owner in
                        NavigationLink {
                            BranchPage(owner: owner.key, handle: owner.handle, tree: tree)
                        } label: {
                            MenuRow(title: owner.key == session.myKey ? "\(owner.handle) (you)" : owner.handle, icon: "leaf.fill")
                        }
                    }
                } header: {
                    heading("Branches")
                }
            }
            if let problem {
                Section { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            }
        }
        .refreshable { await load() }
        .task { if loading { await load() } }
    }

    private func heading(_ words: String) -> some View {
        Text(words).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
    }

    private func load() async {
        guard let myKey = session.myKey else { loading = false; return }
        do {
            tree = try await Board.linkTree(sysop: session.system?.sysop, myKey: myKey)
            problem = nil
        } catch {
            problem = Board.explain(error)
        }
        loading = false
    }

    /// The trunk and every Public branch, as plain text with the links in it.
    private func shareText() -> String {
        var parts: [String] = []
        if let trunk, !trunk.links.isEmpty {
            parts.append(LinkText.block(SystemName.shared.name, trunk.links))
        }
        for branch in tree where branch.side == .public && !branch.links.isEmpty && !session.hidden.contains(branch.owner) {
            parts.append(LinkText.block(branch.handle, branch.links))
        }
        return parts.isEmpty ? "\(SystemName.shared.name) link tree: no public links yet." : parts.joined(separator: "\n\n")
    }
}

/// One user's two branches. You see their Board branch only because you're on the board.
struct BranchPage: View {
    @EnvironmentObject private var session: Session
    let owner: String
    let handle: String
    let tree: [Board.LinkBranch]

    private func links(_ side: BranchSide) -> [LinkItem] {
        tree.first { $0.owner == owner && $0.side == side }?.links ?? []
    }

    var body: some View {
        MenuFrame(page: "\(handle)'s Branches", glyph: "leaf.fill") {
            Section {
                if links(.public).isEmpty {
                    EmptyLine("Nothing here.", icon: "link")
                } else {
                    LinkRows(links: links(.public))
                    #if !os(tvOS)
                    ShareLink(item: LinkText.block(handle, links(.public))) {
                        MenuRow(title: "Share This Branch", icon: "square.and.arrow.up")
                    }
                    #endif
                }
            } header: {
                Text("Public").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            }
            Section {
                if links(.board).isEmpty {
                    EmptyLine("Nothing here.", icon: "link")
                } else {
                    LinkRows(links: links(.board))
                }
            } header: {
                Text("System only").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                Text("Only the system's crew members see these. They're never shared.").font(AppFont.body).foregroundStyle(.primary)
            }
        }
    }
}

/// My two branches, each with its own editor.
struct MyBranchesEditor: View {
    @EnvironmentObject private var session: Session
    let tree: [Board.LinkBranch]
    var saved: () async -> Void

    private func links(_ side: BranchSide) -> [LinkItem] {
        tree.first { $0.owner == session.myKey && $0.side == side }?.links ?? []
    }

    var body: some View {
        MenuFrame(page: "My Branches", glyph: "leaf.fill") {
            Section {
                NavigationLink { BranchEditor(side: .public, start: links(.public), saved: saved) } label: {
                    MenuRow(title: "Public Branch (\(links(.public).count))", icon: "globe")
                }
                NavigationLink { BranchEditor(side: .board, start: links(.board), saved: saved) } label: {
                    MenuRow(title: "System Branch (\(links(.board).count))", icon: "person.3.fill")
                }
            } footer: {
                Text("Public links can be shared outside the system. System links are seen only by the system's crew members. Anything private, just don't post it.")
                    .font(AppFont.body).foregroundStyle(.primary)
            }
        }
    }
}

/// Edit one branch's links: title and web address, in order.
struct BranchEditor: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    let side: BranchSide
    let start: [LinkItem]
    var saved: () async -> Void
    @State private var links: [LinkItem] = []
    /// What was last saved, so autosave knows when there is something new.
    @State private var savedLinks: [LinkItem] = []
    @State private var loaded = false
    @State private var working = false
    @State private var problem: String?

    private var page: String {
        switch side {
        case .trunk: return "The Trunk"
        case .public: return "Public Branch"
        case .board: return "System Branch"
        }
    }

    private var bad: LinkItem? { links.first { LinkText.cleaned($0.url) == nil || $0.title.trimmingCharacters(in: .whitespaces).isEmpty } }

    var body: some View {
        MenuFrame(page: page, glyph: side == .trunk ? "tree.fill" : "leaf.fill") {
            Section {
                ForEach($links) { $link in
                    VStack(alignment: .leading, spacing: 6) {
                        TextField(text: $link.title, prompt: Text("Title").foregroundStyle(.secondary)) { Text("Title") }
                            .font(AppFont.bodyBold)
                        TextField(text: $link.url, prompt: Text("example.com").foregroundStyle(.secondary)) { Text("Web address") }
                            .font(AppFont.body)
                            .phoneKeyboard(.url)
                            .capitalizeOnPhone(.never)
                            .autocorrectionDisabled()
                        if !link.url.isEmpty && LinkText.cleaned(link.url) == nil {
                            Text("That isn't a web address.").font(AppFont.body).foregroundStyle(.red)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .onDelete { links.remove(atOffsets: $0) }
                .onMove { links.move(fromOffsets: $0, toOffset: $1) }
                Button {
                    links.append(LinkItem(title: "", url: ""))
                } label: {
                    MenuRow(title: "Add a Link", icon: "plus.circle.fill")
                }
            } header: {
                Text("Links, in order").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                Text(side == .board ? "Only the system's crew members see these." : "These can be shared outside the system.")
                    .font(AppFont.body).foregroundStyle(.primary)
            }
            Section {
                AutosaveStatus(working: working, dirty: links != savedLinks, ready: bad == nil,
                               notReady: "Not saved: every link needs a title and a web address.")
            } footer: {
                if let problem {
                    Text(problem).font(AppFont.body).foregroundStyle(.red)
                }
            }
        }
        #if os(iOS)
        .environment(\.editMode, .constant(.active))
        #endif
        .autosave($links, dirty: loaded && links != savedLinks, ready: bad == nil) { await save() }
        .onAppear {
            guard !loaded else { return }
            links = start
            savedLinks = start
            loaded = true
        }
    }

    private func save() async {
        guard let myKey = session.myKey else { return }
        working = true
        problem = nil
        let clean = links.map { LinkItem(id: $0.id, title: $0.title.trimmingCharacters(in: .whitespaces),
                                         url: LinkText.cleaned($0.url) ?? $0.url) }
        do {
            try await Board.saveBranch(side, links: clean, handle: session.me?.handle ?? "", myKey: myKey)
            savedLinks = links
            await saved()
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }
}

/// A branch's links: tap one to open it (Apple TV has no browser, so it shows the address).
struct LinkRows: View {
    let links: [LinkItem]

    var body: some View {
        ForEach(links) { link in
            #if os(tvOS)
            VStack(alignment: .leading, spacing: 2) {
                Text(link.title).font(AppFont.bodyBold)
                Text(link.url).font(AppFont.body).foregroundStyle(.secondary)
            }
            #else
            if let url = URL(string: link.url) {
                // REM: amber 289: leaving Legend asks once, then follows your choice (OutsideLinks.swift).
                OutsideLink(url: url) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(link.title).font(AppFont.bodyBold).foregroundStyle(.primary)
                        Text(link.url).font(AppFont.body).foregroundStyle(.secondary)
                    }
                }
            }
            #endif
        }
    }
}

enum LinkText {
    /// A web address made whole: https:// added if it's missing; nil if it isn't one.
    static func cleaned(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }
        if !text.lowercased().hasPrefix("http://") && !text.lowercased().hasPrefix("https://") { text = "https://" + text }
        guard let url = URL(string: text), let host = url.host, host.contains(".") else { return nil }
        return text
    }

    /// One branch as shareable text.
    static func block(_ name: String, _ links: [LinkItem]) -> String {
        ([name] + links.map { "\($0.title): \($0.url)" }).joined(separator: "\n")
    }
}
