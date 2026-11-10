//
//  FeedTab.swift
//  Legend
//
//  The public feed: every public post on the system, newest first. Your own page (profile + personal feed) is the
//  Profile tab.
//  REM: his words, 2026-11-02: "i want the feed tab to be the public feed of everyone in the smitty bunch app or legend
//  app or the metephoracal bullitin board members". (Build 50 had Feed as your own page; that moved to Profile.)

import PhotosUI
import SwiftUI

struct FeedTab: View {
    @EnvironmentObject private var session: Session
    /// REM: his feedback, build 56 (2026-11-02): "The feed tab should have two feed tabs nested. Everything feeds and a
    /// people you follow feed".
    @AppStorage("feedTabFollowing") private var following = false
    /// REM: amber 283 (Rep Crew 662decc, the Lobby): a third tab, Your Level, the shared feed filtered by fitness level
    /// REM: (LevelFeed.swift). Its own switch, so the Everything/Following choice is kept when you come back from it.
    @AppStorage("feedTabLevel") private var byLevel = false
    @State private var posted = 0

    private var pick: Binding<String> {
        Binding(get: { byLevel ? "level" : (following ? "following" : "everything") },
                set: { value in
                    byLevel = value == "level"
                    if value != "level" { following = value == "following" }
                })
    }

    var body: some View {
        MenuFrame(page: "Feed") {
            if session.me != nil {
                // REM: amber 153 / 153.1, Legend 65 (Nov 2): "Tabs at top feed in middle and text box to compose a message
                // REM: and post button below. Use highlight color." The New Post button moved to the compose bar below.
                Section {
                    Picker("Feed", selection: pick) {
                        Text("Everything").tag("everything")
                        Text("Following").tag("following")
                        Text("Your Level").tag("level")
                    }
                    .accessibilityIdentifier("feedPicker")
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                }
                if byLevel {
                    LevelFeed()
                } else {
                    if session.can(.writeNotes) {
                        Section {
                            NavigationLink { NotesRequested() } label: {
                                MenuRow(title: "Community Notes Requested", icon: "flag.fill")   // REM: LF-008: "'notes' is too vague"
                            }
                        }
                    }
                    FeedFrame(kind: following ? .following : .everyone)
                        .id("\(following)-\(posted)")
                }
            } else {
                Section { ProgressView() }
            }
        }
        .refreshable { await session.loadFriends() }
        #if !os(tvOS)
        .safeAreaInset(edge: .bottom) {
            // Your Level shares through its own Share at Your Level button (a topic and your level go with each post).
            if session.me != nil && !byLevel { FeedComposeBar(posted: $posted) }
        }
        #endif
    }
}

#if !os(tvOS)
/// Amber 153: the compose box along the bottom of the Feed, with Post below it in the highlight color.
/// A picture still goes through the full New Post sheet (the photo button opens it).
struct FeedComposeBar: View {
    @EnvironmentObject private var session: Session
    @Binding var posted: Int
    @State private var draft = ""
    @State private var working = false
    @State private var composing = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("What's new?", text: $draft, axis: .vertical)
                .font(AppFont.body).lineLimit(1...5)
                .padding(10)
                .background(.background, in: RoundedRectangle(cornerRadius: 10))
                .accessibilityIdentifier("feedCompose")
            HStack {
                Button { composing = true } label: { Label("Picture", systemImage: "photo").font(AppFont.body) }
                    .buttonStyle(.bordered).tint(ButtonBlue.text)
                Spacer()
                if working { ProgressView() }
                Button { Task { await post() } } label: {
                    Label("Post", systemImage: "paperplane.fill").font(AppFont.bodyBold)
                }
                .buttonStyle(.borderedProminent)
                .tint(ButtonBlue.filled)
                .disabled(working || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
        }
        .padding(12)
        .background(.bar)
        .sheet(isPresented: $composing) { ComposePost { posted += 1 } }
    }

    private func post() async {
        guard let me = session.me, let key = session.myKey else { return }
        working = true
        do {
            try await Board.post(draft.trimmingCharacters(in: .whitespacesAndNewlines), handle: me.handle, myKey: key)
            draft = ""
            posted += 1
            problem = nil
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }
}
#endif

/// A big New Post button and its compose sheet, at the top of the Feed and Profile tabs.
/// REM: his feedback, build 57 (2026-11-02, as navyd1ver): "This post is burried and not conspicuous. It should be on the
/// feed tab and in the profile tab."
struct NewPostButton: View {
    @Binding var posted: Int
    @State private var composing = false

    var body: some View {
        #if !os(tvOS)
        Section {
            Button { composing = true } label: {
                Label("New Post", systemImage: "square.and.pencil")
                    .font(AppFont.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(ButtonBlue.filled)
            .listRowBackground(Color.clear)
        }
        .sheet(isPresented: $composing) { ComposePost { posted += 1 } }
        #endif
    }
}

#if !os(tvOS)
private struct ComposePost: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    let done: () -> Void
    @State private var text = ""
    @State private var working = false
    @State private var problem: String?
    // REM: his words, 2026-11-03: "i want posts to be multimedia if the imbed a youtube link or a picture from their
    // camera". Step 1: one picture per post, from the photo library or (iPhone/iPad) the camera.
    @State private var picture: Data?
    @State private var pick: PhotosPickerItem?
    @State private var takingPhoto = false

    private var canPost: Bool {
        !working && (picture != nil || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What's new?", text: $text, axis: .vertical).font(AppFont.body).lineLimit(4...12)
                } footer: {
                    Text(session.me?.feedPrivate == true
                         ? "Your posts show on your page and to your friends."
                         : "Your posts show on your page and in the Feed tab for everyone.")
                        .font(AppFont.body)
                }
                Section {
                    if let picture, let image = BoardImages.cgImage(from: picture) {
                        Image(decorative: image, scale: 1).resizable().scaledToFit()
                            .frame(maxHeight: 320).clipShape(RoundedRectangle(cornerRadius: 10))
                            .accessibilityLabel("The picture for your post")
                        Button(role: .destructive) { self.picture = nil } label: {
                            Label("Remove Picture", systemImage: "trash").font(AppFont.body)
                        }
                    }
                    PhotosPicker(selection: $pick, matching: .images) {
                        Label(picture == nil ? "Add a Picture" : "Choose a Different Picture", systemImage: "photo")
                            .font(AppFont.bodyBold)
                    }
                    #if os(iOS)
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { takingPhoto = true } label: {
                            Label("Take a Photo", systemImage: "camera").font(AppFont.bodyBold)
                        }
                    }
                    #endif
                }
                if let problem { Section { Text(problem).font(AppFont.body).foregroundStyle(.red) } }
            }
            .navigationTitle("New Post")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Post") { Task { await post() } }.disabled(!canPost)
                }
            }
            .onChange(of: pick) { _, item in
                guard let item else { return }
                Task {
                    let data = try? await item.loadTransferable(type: Data.self)
                    pick = nil
                    use(data)
                }
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $takingPhoto) {
                CameraPicker { data in
                    takingPhoto = false
                    if let data { use(data) }
                }
                .ignoresSafeArea()
            }
            #endif
        }
    }

    private func use(_ data: Data?) {
        guard let data, let ready = BoardImages.prepared(data) else {
            problem = "That picture couldn't be used. Try another."
            return
        }
        problem = nil
        picture = ready
    }

    private func post() async {
        guard let key = session.myKey, let me = session.me else { return }
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        working = true
        do {
            try await Board.post(body, image: picture, handle: me.handle, myKey: key)
            session.log("%UN posted\(picture == nil ? "" : " a picture"): \"\(String(body.prefix(120)))\"")
            done()
            dismiss()
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }
}
#endif

#if os(iOS)
/// Apple's camera screen. Hands back the photo taken, or nil if cancelled. Nothing is saved to the photo library.
struct CameraPicker: UIViewControllerRepresentable {
    let finished: (Data?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(finished: finished) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let finished: (Data?) -> Void
        init(finished: @escaping (Data?) -> Void) { self.finished = finished }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let image = info[.originalImage] as? UIImage
            finished(image?.jpegData(compressionQuality: 0.9))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finished(nil) }
    }
}
#endif
