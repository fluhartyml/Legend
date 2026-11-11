//
//  CallersMedia.swift
//  Legend
//
//  Sysop Menu → Callers → Callers' Media (and Users Menu → Moderation): every caller's profile picture, banner and My
//  Media upload, with Take Down / Restore.
//  REM: his feedback, build 56 (2026-11-02): "Is this where the sysop can see user's personal media like avatars and
//  banners or anything uploaded so the sysop can remove objectionable media?" The Media Library row is the board's own
//  pictures; this is the callers'. Who may use it: Security Levels → Moderate Callers' Media (starts at 55).
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

/// Callers' Media on its own page (Users Menu → Moderation, for moderators who can't open the Sysop Menu).
struct CallersMedia: View {
    var body: some View {
        MenuFrame(page: "Crew Media") { CallersMediaSections() }
    }
}

/// The callers' sections, shown inside the central Media Library and on the moderators' page.
/// REM: his words, 2026-11-02: "i thought this could be the media engine central to legend so user media and system media
/// wasnt spread out".
struct CallersMediaSections: View {
    @EnvironmentObject private var session: Session
    @State private var callers: [Caller] = []
    @State private var pictures: [String: Data] = [:]
    @State private var uploads: [(item: MediaItem, owner: String)] = []
    @State private var uploadData: [String: Data] = [:]
    @State private var down: Set<String> = []
    @State private var loading = true
    @State private var working = false
    @State private var problem: String?

    private var handles: [String: String] { Dictionary(callers.map { ($0.id, $0.handle) }, uniquingKeysWith: { a, _ in a }) }

    var body: some View {
        Group {
            if loading { Section { ProgressView() } }
            Section {
                let withPictures = callers.filter { c in CallerPictureKind.allCases.contains { pictures[$0.recordName(c.id)] != nil } }
                if !loading && withPictures.isEmpty {
                    EmptyLine("No profile pictures or banners yet.", icon: "person.crop.square")
                }
                ForEach(withPictures) { caller in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(caller.handle).font(AppFont.bodyBold)
                        ForEach(CallerPictureKind.allCases, id: \.self) { kind in
                            let name = kind.recordName(caller.id)
                            if let data = pictures[name] { reviewRow(kind == .avatar ? "Profile picture" : "Banner", data: data, target: name) }
                        }
                    }
                    .padding(.vertical, 4)
                }
            } header: { header("Profile pictures and banners") }
            Section {
                if !loading && uploads.isEmpty {
                    EmptyLine("No uploads yet.", icon: "square.and.arrow.up")
                }
                ForEach(uploads, id: \.item.id) { upload in
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(handles[upload.owner] ?? "A crew member") · \(upload.item.added?.formatted(date: .abbreviated, time: .omitted) ?? "")")
                            .font(AppFont.bodyBold)
                        reviewRow(upload.item.title.isEmpty ? "Upload" : upload.item.title, data: uploadData[upload.item.id], target: upload.item.id)
                    }
                    .padding(.vertical, 4)
                }
            } header: { header("Uploads (My Media)") } footer: {
                Text("Taking something down hides it from everyone, its owner included. Restore brings it back.").font(AppFont.body)
            }
            if let problem { Section { Text(problem).font(AppFont.body).foregroundStyle(.red) } }
        }
        .refreshable { await load() }
        .task { await load() }
    }

    private func reviewRow(_ label: String, data: Data?, target: String) -> some View {
        let isDown = down.contains(target)
        return HStack(spacing: 12) {
            if let data, let image = BoardImages.cgImage(from: data) {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
                    .frame(width: 72, height: 72).clipShape(RoundedRectangle(cornerRadius: 8))
                    .opacity(isDown ? 0.35 : 1)
            } else {
                RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.2)).frame(width: 72, height: 72)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(label).font(AppFont.body)
                if isDown { Text("Taken down").font(AppFont.body).foregroundStyle(.red) }
            }
            Spacer()
            Button(isDown ? "Restore" : "Take Down", role: isDown ? nil : .destructive) {
                Task { await setDown(target, !isDown) }
            }
            .buttonStyle(.borderless).font(AppFont.bodyBold).disabled(working)
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
    }

    private func setDown(_ target: String, _ on: Bool) async {
        guard let key = session.myKey else { return }
        working = true; problem = nil
        do {
            try await Board.takeDown(target, on, myKey: key)
            session.log(on ? "%UN took down a picture" : "%UN restored a picture")
            down = Board.takenDown
            if target.hasPrefix(CallerPictureKind.avatar.rawValue) || target.hasPrefix(CallerPictureKind.banner.rawValue),
               let owner = callers.first(where: { c in CallerPictureKind.allCases.contains { $0.recordName(c.id) == target } }) {
                await CallerPictures.shared.load(owner.id, myKey: key, force: true)
            }
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }

    private func load() async {
        guard let key = session.myKey else { return }
        do {
            if let info = session.system { await Board.loadTakedowns(info: info, myKey: key) }
            down = Board.takenDown
            callers = try await Board.allCallers().sorted { $0.handle.localizedCompare($1.handle) == .orderedAscending }
            var found: [String: Data] = [:]
            for caller in callers {
                for kind in CallerPictureKind.allCases {
                    if let data = await Board.callerPictureForReview(kind, of: caller.id, myKey: key) { found[kind.recordName(caller.id)] = data }
                }
            }
            pictures = found
            uploads = try await Board.allCallerMedia(myKey: key)
            loading = false
            for upload in uploads where uploadData[upload.item.id] == nil {
                if let data = try? await Board.mediaData(upload.item.id) { uploadData[upload.item.id] = data }
            }
            problem = nil
        } catch {
            problem = Board.explain(error)
        }
        loading = false
    }
}

/// Users Menu → Moderation → Complaints: what callers reported (one-liners so far), with Take Down / Restore.
/// REM: his words, 2026-11-02: "moderators should be allowed to take down objectional material by complaint of a user".
/// A one-liner taken down here is hidden on this board only; other boards' moderators decide for theirs.
struct ComplaintsScreen: View {
    @EnvironmentObject private var session: Session
    @State private var complaints: [Board.Complaint]?
    @State private var down: Set<String> = []
    @State private var handles: [String: String] = [:]
    @State private var problem: String?

    var body: some View {
        MenuFrame(page: "Complaints") {
            if let complaints {
                if complaints.isEmpty { Section { EmptyLine("No complaints.", icon: "checkmark.shield") } }
                ForEach(complaints) { c in
                    Section {
                        Text(c.excerpt).font(AppFont.body)
                        Text(c.what).font(AppFont.body).foregroundStyle(.secondary)
                        Text("Reported by \(handles[c.by] ?? "a crew member") · \(c.made?.formatted(date: .abbreviated, time: .shortened) ?? "")")
                            .font(AppFont.body).foregroundStyle(.secondary)
                        let isDown = down.contains(c.target)
                        Button(isDown ? "Restore" : "Take Down", role: isDown ? nil : .destructive) { Task { await setDown(c.target, !isDown) } }
                            .font(AppFont.bodyBold)
                    }
                }
            } else if problem == nil {
                Section { ProgressView() }
            }
            if let problem { Section { Text(problem).font(AppFont.body).foregroundStyle(.red) } }
        }
        .refreshable { await load() }
        .task { await load() }
    }

    private func setDown(_ target: String, _ on: Bool) async {
        guard let key = session.myKey else { return }
        do {
            try await Board.takeDown(target, on, myKey: key)
            session.log(on ? "%UN took down reported content" : "%UN restored reported content")
            down = Board.takenDown
        } catch { problem = Board.explain(error) }
    }

    private func load() async {
        guard let key = session.myKey else { return }
        do {
            if let info = session.system { await Board.loadTakedowns(info: info, myKey: key) }
            down = Board.takenDown
            complaints = try await Board.complaints(myKey: key)
            if let all = try? await Board.allCallers() { handles = Dictionary(all.map { ($0.id, $0.handle) }, uniquingKeysWith: { a, _ in a }) }
            problem = nil
        } catch {
            problem = Board.explain(error)
        }
    }
}
