//
//  DayEntry.swift
//  Legend
//
//  Today's Entry on a challenge's page: one screen with a quick note, a photo and a voice memo for that day.
//
//  REM: amber 031, his word 2026-11-06: "the rest are yes … please use it as a roadmap to code" — "one entry screen with a
//  REM: quick note, a photo and a voice memo" (Daylio, IMG_0793). Rep Crew's part: a day of a challenge.
//  REM: Claude's calls (his "dont wait on me", 11-08): kept on this device as files in Application Support, one folder per
//  REM: challenge day, so no new iCloud record type (that needs a Deploy to Production click, like the 214–217 batch).
//  REM: The photo is picked from Photos (no camera prompt); the voice memo asks for the microphone the first time you tap
//  REM: Record, which is when the reason is plain (line 001.5). iPhone, iPad and Mac. Apple TV has no microphone or Photos.
//
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

#if !os(tvOS)
import AVFoundation
import PhotosUI
import SwiftUI

enum DayEntryStore {
    static func folder(_ challenge: Challenge, _ day: Date) -> URL {
        let base = URL.applicationSupportDirectory.appending(path: "DayEntries", directoryHint: .isDirectory)
        let key = "\(Int(challenge.createdAt.timeIntervalSince1970))"
        let date = day.formatted(.iso8601.year().month().day())
        let url = base.appending(path: key).appending(path: date, directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

struct DayEntrySection: View {
    let challenge: Challenge
    var day: Date = .now

    @State private var note = ""
    @State private var photo: Data?
    @State private var pickerItem: PhotosPickerItem?
    @State private var hasMemo = false
    @State private var recorder: AVAudioRecorder?
    @State private var player: AVAudioPlayer?
    @State private var problem: String?
    @State private var loaded = false

    private var folder: URL { DayEntryStore.folder(challenge, day) }
    private var noteURL: URL { folder.appending(path: "note.txt") }
    private var photoURL: URL { folder.appending(path: "photo.jpg") }
    private var memoURL: URL { folder.appending(path: "memo.m4a") }

    var body: some View {
        Section {
            TextField("A quick note about today", text: $note, axis: .vertical)
                .font(AppFont.body).lineLimit(2...6)
                .onChange(of: note) { _, text in try? text.write(to: noteURL, atomically: true, encoding: .utf8) }
                .accessibilityIdentifier("dayNote")

            if let photo, let image = PlatformImage(data: photo) {
                Image(platformImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12))
                    .accessibilityLabel("Today's photo")
            }
            HStack {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label(photo == nil ? "Add Photo" : "Change Photo", systemImage: "photo").font(AppFont.bodyBold)
                }
                .buttonStyle(.bordered).tint(ButtonBlue.text)
                if photo != nil {
                    Button(role: .destructive) { try? FileManager.default.removeItem(at: photoURL); photo = nil } label: {
                        Text("Remove Photo").font(AppFont.body)
                    }
                    .buttonStyle(.bordered)
                }
            }

            HStack {
                if recorder != nil {
                    Button { stopRecording() } label: { Label("Stop", systemImage: "stop.circle.fill").font(AppFont.bodyBold) }
                        .buttonStyle(.borderedProminent).tint(.red)
                } else {
                    Button { Task { await record() } } label: {
                        Label(hasMemo ? "Record Again" : "Record Voice Memo", systemImage: "mic.fill").font(AppFont.bodyBold)
                    }
                    .buttonStyle(.bordered).tint(ButtonBlue.text)
                    if hasMemo {
                        Button { play() } label: { Label("Play", systemImage: "play.fill").font(AppFont.bodyBold) }
                            .buttonStyle(.bordered).tint(ButtonBlue.text)
                    }
                }
            }
            if let problem { Text(problem).font(AppFont.body).foregroundStyle(.secondary) }
        } header: {
            Text("Today's Entry").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            Text("Kept on this device.").font(AppFont.body)
        }
        .task { load() }
        .onChange(of: pickerItem) { _, item in
            Task {
                guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                try? data.write(to: photoURL)
                photo = data
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        note = (try? String(contentsOf: noteURL, encoding: .utf8)) ?? ""
        photo = try? Data(contentsOf: photoURL)
        hasMemo = FileManager.default.fileExists(atPath: memoURL.path())
    }

    private func record() async {
        problem = nil
        guard await AVAudioApplication.requestRecordPermission() else {
            problem = "The microphone is off for Rep Crew Accountability. Turn it on in the Settings app, Privacy & Security, Microphone."
            return
        }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1]
        guard let rec = try? AVAudioRecorder(url: memoURL, settings: settings), rec.record() else {
            problem = "The voice memo couldn't start."
            return
        }
        recorder = rec
    }

    private func stopRecording() {
        recorder?.stop()
        recorder = nil
        hasMemo = FileManager.default.fileExists(atPath: memoURL.path())
    }

    private func play() {
        player = try? AVAudioPlayer(contentsOf: memoURL)
        player?.play()
    }
}

#if os(macOS)
typealias PlatformImage = NSImage
extension Image { init(platformImage: NSImage) { self.init(nsImage: platformImage) } }
#else
typealias PlatformImage = UIImage
extension Image { init(platformImage: UIImage) { self.init(uiImage: platformImage) } }
#endif
#endif
