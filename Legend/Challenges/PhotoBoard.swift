//
//  PhotoBoard.swift
//  Legend
//
//  A challenge's photo strip: anyone in the challenge adds one from the camera or their library; everyone sees the
//  thumbnails; tap one for full size, then Save or Share it.
//
//  REM: blueprint 7.2 (Q7: "Everything from Rep Crew comes over, including PhotoBoard"), his yes 2026-11-27 17:3x: "yes
//  REM: build all seven in legend". Ported from Rep Crew's PhotoBoard.swift. His Rep Crew words, 2026-10-22: "maybe the crew
//  REM: is at a gym doing challenges together perhaps a crewmember takes a picture of the team on the treadmills or someone
//  REM: doing swiming laps" · "i want anyone to be able to long press on a photo or something similar to save to their
//  REM: camera roll" · "the leader can kick ban anyone that posts pervy pictures".
//  REM: Legend's way where they differ ("legend bbs is the tie breaker"): no "…" menu (his no_overflow_menus rule, 11-05),
//  REM: so the viewer's actions are their own buttons; Save goes through the share sheet (Save Image / Add to Photos), so
//  REM: no new photo-library permission; Report goes to the head coach as a BoardReport, like every Legend report.
//  REM: Two Legend-only record types in Rep Crew's container (LegendTypes), so nothing shows on Smitty's phones:
//    LegendCrewPhoto     crewID, senderID, senderName, takenAt, thumb (JPEG ≤400 px), image (JPEG ≤1600 px)
//    LegendPhotoRemoval  name = removed.<photo ID>; crewID, photoID, removedBy. Counted only when the challenge's leader
//                        or an officer wrote it (CloudKit lets only a record's creator delete it).
//  ⚠️ SCHEMA: both are in RepCrew-Container-LegendTypes.ckdb; they need importing into Development and Deploy Schema
//  ⚠️ Changes (his click) before a TestFlight build can use them. Until then the strip shows "No photos yet."
//  REM: Apple's on-device check (ContentFilter, A-269) runs before a post and on every thumbnail shown, as in Rep Crew.
//

#if !os(tvOS)
import CloudKit
import CoreTransferable
import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct CrewPhoto: Identifiable {
    let id: String
    let crewID: String
    let senderID: String
    let senderName: String
    let takenAt: Date
    let thumb: Data?
}

extension SharedChallenges {
    /// A JPEG at most `longestSide` pixels on its long side, written to a temporary file for upload.
    nonisolated static func jpegFile(_ data: Data, longestSide: Int) -> URL? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.75] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? url : nil
    }

    static func postPhoto(_ data: Data, crewID: String, senderName: String, crewKey: String) async -> Bool {
        guard let thumb = jpegFile(data, longestSide: 400), let full = jpegFile(data, longestSide: 1600) else { return false }
        defer { try? FileManager.default.removeItem(at: thumb); try? FileManager.default.removeItem(at: full) }
        let record = CKRecord(recordType: LegendTypes.crewPhoto)
        record["crewID"] = crewID
        record["senderID"] = crewKey
        record["senderName"] = senderName
        record["takenAt"] = Date.now
        record["thumb"] = CKAsset(fileURL: thumb)
        record["image"] = CKAsset(fileURL: full)
        return (try? await space.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)) != nil
    }

    /// The challenge's photos, newest first. Leaves out removed, hidden, banned and flagged ones.
    static func photos(crewID: String, leaderID: String, officers: Set<String>, crewKey: String) async -> [CrewPhoto] {
        let query = CKQuery(recordType: LegendTypes.crewPhoto, predicate: NSPredicate(format: "crewID == %@", crewID))
        guard let (results, _) = try? await space.records(matching: query, desiredKeys: ["crewID", "senderID", "senderName", "takenAt", "thumb"],
                                                          resultsLimit: 200) else { return [] }
        var removed: Set<String> = []
        let removals = CKQuery(recordType: LegendTypes.photoRemoval, predicate: NSPredicate(format: "crewID == %@", crewID))
        if let (found, _) = try? await space.records(matching: removals) {
            for record in found.compactMap({ try? $0.1.get() }) {
                guard let by = creator(of: record, crewKey: crewKey), by == leaderID || officers.contains(by),
                      let id = record["photoID"] as? String else { continue }
                removed.insert(id)
            }
        }
        let banned = await banned(crewID: crewID, leaderID: leaderID, crewKey: crewKey)
        let hidden = await MainActor.run { hiddenKeys }
        let reported = PhotoReports.hidden
        var shown: [CrewPhoto] = []
        for record in results.compactMap({ try? $0.1.get() }) {
            guard let sender = record["senderID"] as? String, creator(of: record, crewKey: crewKey) == sender,
                  !removed.contains(record.recordID.recordName), !reported.contains(record.recordID.recordName),
                  !banned.contains(sender), !hidden.contains(sender) else { continue }
            let thumb = ((record["thumb"] as? CKAsset)?.fileURL).flatMap { try? Data(contentsOf: $0) }
            if let thumb, await ContentFilter.isSensitive(thumb) { continue }
            shown.append(CrewPhoto(id: record.recordID.recordName, crewID: crewID, senderID: sender,
                                   senderName: record["senderName"] as? String ?? "Crew member",
                                   takenAt: record["takenAt"] as? Date ?? record.creationDate ?? .now, thumb: thumb))
        }
        return shown.sorted { $0.takenAt > $1.takenAt }
    }

    static func fullPhoto(_ id: String) async -> Data? {
        guard let record = try? await space.record(for: CKRecord.ID(recordName: id)),
              let url = (record["image"] as? CKAsset)?.fileURL else { return nil }
        return try? Data(contentsOf: url)
    }

    /// Yours: deleted. Someone else's, as leader or officer: hidden on every device.
    static func removePhoto(_ photo: CrewPhoto, crewKey: String) async -> Bool {
        if photo.senderID == crewKey {
            return (try? await space.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: photo.id)])) != nil
        }
        let record = CKRecord(recordType: LegendTypes.photoRemoval, recordID: CKRecord.ID(recordName: "removed.\(photo.id)"))
        record["crewID"] = photo.crewID
        record["photoID"] = photo.id
        record["removedBy"] = crewKey
        return (try? await space.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)) != nil
    }
}

/// Photos you reported: hidden for you on this device right away.
enum PhotoReports {
    private static let key = "legend-reported-photos"
    static var hidden: Set<String> { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
    static func hide(_ id: String) { UserDefaults.standard.set(Array(hidden.union([id])), forKey: key) }
}

/// A photo as the share sheet hands it on (Save Image, Add to Photos, Messages…).
struct SharedPhoto: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { $0.data }
    }
}

// MARK: - On a challenge

struct PhotoBoardSection: View {
    @EnvironmentObject private var session: Session
    let crewID: String
    /// The challenge's leader (your key when you lead it).
    let leaderID: String
    let title: String
    /// Only people in the challenge add photos.
    var canAdd = true

    @State private var photos: [CrewPhoto] = []
    @State private var picked: PhotosPickerItem?
    @State private var uploading = false
    @State private var note: String?
    @State private var viewing: CrewPhoto?
    @State private var choosingMedia = false
    #if os(iOS)
    @State private var camera = false
    #endif

    private var crewKey: String { session.myKey ?? "" }
    private var officers: Set<String> { session.system.map { Set([$0.sysop] + $0.coSysops) } ?? [] }
    private var isLeader: Bool { leaderID == crewKey || officers.contains(crewKey) }

    var body: some View {
        Section {
            if canAdd {
                // One button per row: two buttons in one List row both fire on a tap (Rep Crew build 35).
                #if os(iOS)
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { camera = true } label: {
                        Label("Take Photo", systemImage: "camera.fill").font(AppFont.bodyBold)
                    }
                    .disabled(uploading)
                    .accessibilityIdentifier("photoBoardCamera")
                }
                #endif
                PhotosPicker(selection: $picked, matching: .images) {
                    Label("Choose Photo", systemImage: "photo.on.rectangle").font(AppFont.bodyBold)
                }
                .disabled(uploading)
                .accessibilityIdentifier("photoBoardChoose")
                // REM: 11-28 his "Bring everything from repcrew accountability over": Rep Crew's photo board also took a
                // REM: Crew Media picture. Here it's Legend's own Media Library (Crew Media, My Media, Clip Art).
                Button { choosingMedia = true } label: {
                    Label("Choose from Media Library", systemImage: "photo.stack").font(AppFont.bodyBold)
                }
                .disabled(uploading)
                .accessibilityIdentifier("photoBoardMedia")
            }
            if uploading {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Sharing your photo…").font(AppFont.body)
                }
            }
            if let note { Text(note).font(AppFont.body) }
            if photos.isEmpty {
                EmptyLine("No photos yet.", icon: "photo")
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 10) {
                        ForEach(photos) { photo in
                            Button { viewing = photo } label: { thumbnail(photo) }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Photo from \(photo.senderName)")
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.hidden)
            }
        } header: {
            Text("Photos").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            if canAdd { Text("Everyone in \(title) sees them.").font(AppFont.body) }
        }
        .task(id: crewID) { await load() }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) { await upload(data) }
                picked = nil
            }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $camera) {
            CameraPicker { data in
                camera = false
                if let data { Task { await upload(data) } }
            }
            .ignoresSafeArea()
        }
        #endif
        .sheet(isPresented: $choosingMedia) {
            NavigationStack {
                MediaLibraryScreen(page: "Choose a Photo", libraries: [.user, .clipArt]) { data in
                    choosingMedia = false
                    Task { await upload(data) }
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { choosingMedia = false }.font(AppFont.body)
                    }
                }
            }
            #if os(macOS)
            .frame(minWidth: 560, idealWidth: 640, minHeight: 560, idealHeight: 680)
            #endif
        }
        .sheet(item: $viewing) { photo in
            PhotoViewer(photo: photo, isMine: photo.senderID == crewKey, isLeader: isLeader,
                        canBan: leaderID == crewKey && photo.senderID != crewKey) { action in
                await act(action, on: photo)
            }
        }
    }

    private func thumbnail(_ photo: CrewPhoto) -> some View {
        Group {
            if let data = photo.thumb, let image = BoardImages.cgImage(from: data) {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                Image(systemName: "photo").font(AppFont.title).foregroundStyle(.secondary)
            }
        }
        .frame(width: 96, height: 96)
        .background(Color.secondary.opacity(0.15))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func load() async {
        guard !crewID.isEmpty, !crewKey.isEmpty else { return }
        photos = await SharedChallenges.photos(crewID: crewID, leaderID: leaderID, officers: officers, crewKey: crewKey)
    }

    private func upload(_ data: Data) async {
        uploading = true
        note = nil
        defer { uploading = false }
        if await ContentFilter.isSensitive(data) {
            note = "This photo can't be shared with the crew."
            return
        }
        let name = session.me?.handle ?? ""
        if await SharedChallenges.postPhoto(data, crewID: crewID, senderName: name.isEmpty ? "A crew member" : name, crewKey: crewKey) {
            await load()
        } else {
            note = "It didn't upload. Check iCloud in Settings and try again."
        }
    }

    /// Carries out what was picked in the viewer; true when it worked.
    private func act(_ action: PhotoAction, on photo: CrewPhoto) async -> Bool {
        let done: Bool
        switch action {
        case .remove:
            done = await SharedChallenges.removePhoto(photo, crewKey: crewKey)
        case .report:
            let reported = Caller(id: photo.senderID, handle: photo.senderName, realName: "")
            done = (try? await Board.sendReport(on: reported, from: session.me?.handle ?? "",
                                                reason: "Photo on \(title) (\(photo.id))")) != nil
            if done {
                PhotoReports.hide(photo.id)
                note = "Reported. The head coach reviews every report, and the photo is hidden for you."
            }
        case .block:
            done = (try? await session.setBlocked(photo.senderID, true)) != nil
            if done { note = "\(photo.senderName) is blocked. Unblock in Settings." }
        case .ban:
            let listing = SharedChallenge(id: crewID, title: title, startDate: .now, days: 1, goals: [],
                                          leaderID: crewKey, leaderName: "", isPublic: false)
            let banned = await SharedChallenges.ban(listing, memberID: photo.senderID, name: photo.senderName, crewKey: crewKey)
            let removed = await SharedChallenges.removePhoto(photo, crewKey: crewKey)
            done = banned && removed
        }
        if done { await load() }
        return done
    }
}

enum PhotoAction: String, Identifiable {
    case remove, report, block, ban
    var id: String { rawValue }
}

private struct PhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    let photo: CrewPhoto
    let isMine: Bool
    let isLeader: Bool
    let canBan: Bool
    let perform: (PhotoAction) async -> Bool

    @State private var full: Data?
    @State private var confirming: PhotoAction?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let data = full ?? photo.thumb, let image = BoardImages.cgImage(from: data) {
                        Image(decorative: image, scale: 1).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .accessibilityLabel("Photo from \(photo.senderName)")
                    }
                    if full == nil { ProgressView() }
                    Text("\(photo.senderName) · \(photo.takenAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(AppFont.body)
                }
                Section {
                    // REM: his Rep Crew word: "long press on a photo or something similar to save to their camera roll".
                    // REM: The share sheet's Save Image (iPhone, iPad) or Add to Photos (Mac) does it with no new permission.
                    if let full {
                        ShareLink(item: SharedPhoto(data: full), preview: SharePreview("Photo from \(photo.senderName)")) {
                            Label("Save or Share", systemImage: "square.and.arrow.up").font(AppFont.bodyBold)
                        }
                    }
                    if isMine || isLeader {
                        Button(role: .destructive) { confirming = .remove } label: {
                            Label("Remove Photo", systemImage: "trash").font(AppFont.body)
                        }
                    }
                    if !isMine {
                        Button { confirming = .report } label: {
                            Label("Report Photo", systemImage: "exclamationmark.bubble").font(AppFont.body)
                        }
                        Button { confirming = .block } label: {
                            Label("Block \(photo.senderName)", systemImage: "hand.raised.fill").font(AppFont.body)
                        }
                        if canBan {
                            Button(role: .destructive) { confirming = .ban } label: {
                                Label("Remove Photo and Ban \(photo.senderName)", systemImage: "person.fill.xmark").font(AppFont.body)
                            }
                        }
                    }
                    if failed {
                        Text("That didn't go through. Check iCloud in Settings and try again.").font(AppFont.body)
                    }
                }
            }
            .navigationTitle("Photo")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.font(AppFont.bodyBold)
                }
            }
            .confirmationDialog(question, isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
                                titleVisibility: .visible, presenting: confirming) { action in
                Button(buttonTitle(action), role: .destructive) {
                    Task { if await perform(action) { dismiss() } else { failed = true } }
                }
            }
            .task { full = await SharedChallenges.fullPhoto(photo.id) }
        }
    }

    private var question: String {
        switch confirming {
        case .remove: return "Remove this photo for the whole crew?"
        case .report: return "Report this photo to the head coach?"
        case .block: return "Block \(photo.senderName)?"
        case .ban: return "Remove this photo and ban \(photo.senderName) from the challenge?"
        case nil: return ""
        }
    }

    private func buttonTitle(_ action: PhotoAction) -> String {
        switch action {
        case .remove: return "Remove Photo"
        case .report: return "Report"
        case .block: return "Block"
        case .ban: return "Remove and Ban"
        }
    }
}
#endif
