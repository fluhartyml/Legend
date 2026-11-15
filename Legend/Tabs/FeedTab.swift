//
//  FeedTab.swift
//  Legend
//
//  Home's feeds — the lower frame of the Home tab. There is no Feed tab any more.
//  REM: HIS HYBRID, 2026-11-15: "removing a dedicated feed tab and adding four feeds to two bottom frames" — Home's lower
//  REM: frame holds the public feed and the people-you-follow feed; Profile's lower frame holds your private feed and
//  REM: your public one (ProfileTab.swift). "home would have the home content on the top frame and the public feed /
//  REM: friends you follow feed". The bar stays at five tabs or fewer, so no "More" (RootTabs.swift).
//  REM: his words, 2026-11-02: "i want the feed tab to be the public feed of everyone in the smitty bunch app or legend
//  REM: app or the metephoracal bullitin board members". That public feed is now Home's "Public".
//  REM: Your Level (amber 283) was the Feed tab's third switch; it stays, as the third switch here — not his to lose
//  REM: without asking.

import PhotosUI
import SwiftUI

struct HomeFeeds: View {
    @EnvironmentObject private var session: Session
    /// REM: his feedback, build 56 (2026-11-02): "Everything feeds and a people you follow feed". "Everything" is
    /// REM: "Public" now, his word 11-15 ("the public feed / friends you follow feed").
    @AppStorage("feedTabFollowing") private var following = false
    /// REM: amber 283 (Rep Crew 662decc, the Lobby): Your Level, the shared feed filtered by fitness level (LevelFeed.swift).
    @AppStorage("feedTabLevel") private var byLevel = false
    @State private var posted = 0

    private var pick: Binding<String> {
        Binding(get: { byLevel ? "level" : (following ? "following" : "public") },
                set: { value in
                    byLevel = value == "level"
                    if value != "level" { following = value == "following" }
                })
    }

    var body: some View {
        if session.me != nil {
            Section {
                Picker("Feed", selection: pick) {
                    Text("Public").tag("public")
                    Text("Following").tag("following")
                    Text("Your Level").tag("level")
                }
                .accessibilityIdentifier("feedPicker")
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
            } header: {
                Text("Feeds").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
                    .accessibilityAddTraits(.isHeader)
            }
            if byLevel {
                LevelFeed()   // shares through its own Share at Your Level button
            } else {
                NewPostButton(posted: $posted)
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
        }
    }
}

/// A big New Post button and its compose sheet, above Home's feeds and on the Profile tab.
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
struct ComposePost: View {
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
                         : "Your posts show on your page and in the public feed on Home.")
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
