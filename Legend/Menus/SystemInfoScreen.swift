//
//  SystemInfoScreen.swift
//  Legend
//
//  System Info: the board's name, the Sysop's name, the board's web address, the Shuttle's message and every
//  picture Legend shows (Renegade's *P system configuration, read by the MCI codes %BN, %SN and %BP).
//  The Sysop's alone.
//  REM: his word, 2026-10-31: "the first menu i am going to focus on is the sysop menu" · "we are going touse legend
//  as my bbs name" · his MCI checklist note on %BP: "WEb address". Claude proposed this screen; his "yes".
//  ⛔ REM: his principle, 2026-10-31: "all the images we use are or should be user replaceable configuration is what
//  makes this app belong to the users" · "if we make that whole section configurable yes it probably will be".
//  REM: only the Sysop made the System record, so only the Sysop's save sticks in CloudKit.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

#if !os(tvOS)
import PhotosUI
#endif
import SwiftUI
import UniformTypeIdentifiers

struct SystemInfoScreen: View {
    @EnvironmentObject private var session: Session
    @State private var name = ""
    @State private var sysopName = ""
    @State private var webAddress = ""
    @State private var shuttleText = ""
    @State private var tagline = ""
    @State private var shuttleBackground = true
    @State private var backgroundNote: String?
    @State private var working = false
    @State private var note: String?
    @State private var problem: String?
    @State private var confirmingMove = false
    @State private var moving = false
    @State private var moveNote: String?
    @ObservedObject private var distribution = Distribution.shared

    var body: some View {
        MenuFrame(page: "System Settings") {
            if !session.isSysop {
                Section { Text("Only the head coach changes System Settings.").font(AppFont.body) }
            } else {
                // REM: GV-126, his word (Legend 177 TestFlight): "Wheres the spell checking predictive text". Spell check and
                // predictive text are back on wherever people write words; they stay off only where suggestions get in the
                // way: names and usernames, flags, codes, web addresses, emails.
                Section {
                    TextField("System name", text: $name).font(AppFont.body)
                } header: {
                    Text("System name").font(AppFont.body)
                } footer: {
                    Text("Shown at the top of every screen, and on the Welcome Screen before anyone signs in.").font(AppFont.body)
                }
                Section {
                    TextField("A line about your system", text: $tagline, axis: .vertical)
                        .font(AppFont.body)
                        .lineLimit(1...3)
                } header: {
                    Text("Tagline or motto").font(AppFont.body)
                } footer: {
                    Text("Shown under the system name on every screen of App Store copies. Test copies show their build there instead.")
                        .font(AppFont.body)
                }
                Section {
                    TextField("Head coach name", text: $sysopName).font(AppFont.body).autocorrectionDisabled()
                } header: {
                    Text("Head coach name").font(AppFont.body)
                } footer: {
                    Text("Left blank, your account name is used.").font(AppFont.body)
                }
                Section {
                    TextField("example.com", text: $webAddress)
                        .font(AppFont.body)
                        .phoneKeyboard(.url)
                        .textContentType(.URL)
                        .capitalizeOnPhone(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Web address").font(AppFont.body)
                }
                Section {
                    TextField(System.starterShuttleText, text: $shuttleText, axis: .vertical)
                        .font(AppFont.body)
                        .lineLimit(2...6)
                } header: {
                    Text("Welcome Screen message").font(AppFont.body)
                } footer: {
                    Text("Shown under the Welcome picture. Left blank, Rep Crew Accountability's own line is used.").font(AppFont.body)
                }
                // REM: menus' pictures are set in the Menu Editor, each with its menu.
                ForEach(BoardImageSlot.allCases.filter { !$0.isMenu }) { slot in
                    BoardImagePicker(slot: slot)
                }
                Section {
                    Toggle(isOn: $shuttleBackground) {
                        Text("Welcome Picture as Background").font(AppFont.bodyBold)
                    }
                    .onChange(of: shuttleBackground) { _, on in Task { await saveBackground(on) } }
                } footer: {
                    Text(backgroundNote ?? "On, the Welcome picture fills the whole Welcome Screen, and its words and buttons sit on frosted glass so they stay readable. Off, the picture shows above the words.")
                        .font(AppFont.body)
                }
                // REM: merge blueprint 0.4 (BoardMove.swift): the head coach's one-time copy of the earlier test setup.
                // Labeled by what it does to you, and it says what it replaces before it runs.
                Section {
                    Button { confirmingMove = true } label: {
                        HStack {
                            Text("Bring Over Earlier Settings").font(AppFont.bodyBold)
                            Spacer()
                            if moving { ProgressView() }
                        }
                    }
                    .disabled(moving)
                    .confirmationDialog("Bring over your earlier settings?", isPresented: $confirmingMove, titleVisibility: .visible) {
                        Button("Bring Them Over") { Task { await bringOver() } }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Your system settings, menus, logon steps, security levels, groups, surveys, pictures and events from the earlier test copy replace the ones here. Coaches, invite lists and each person's settings start fresh.")
                    }
                } header: {
                    Text("Earlier test copy").font(AppFont.body)
                } footer: {
                    Text(moveNote ?? "Copies the setup you made in the earlier test copy. The earlier copy is left as it was.")
                        .font(AppFont.body)
                }
                // REM: standing order — every test copy shows its build.
                // REM: his word 2026-12-15 07:5x: "yes fix the Legend build number everywhere" — App Store copies never show build or commit.
                if !distribution.isAppStore {
                    Section {
                        BuildStampText()
                    } header: {
                        Text("This copy of Rep Crew Accountability").font(AppFont.body)
                    }
                }
                // REM: GV-127, his word (Legend 177 TestFlight): "Save system settings should be the last nine at the bottom"
                // (read as "last line"). The Save button and its "Saved." line are the very last row, after every setting.
                Section {
                    Button { Task { await save() } } label: {
                        HStack {
                            Text("Save System Settings").font(AppFont.bodyBold)
                            Spacer()
                            if working { ProgressView() }
                        }
                    }
                    .disabled(working || name.trimmingCharacters(in: .whitespaces).isEmpty)
                } footer: {
                    if let problem {
                        Text(problem).font(AppFont.body).foregroundStyle(.red)
                    } else if let note {
                        Text(note).font(AppFont.body)
                    }
                }
            }
        }
        .onAppear {
            guard let info = session.system else { return }
            name = info.name
            sysopName = info.sysopName
            webAddress = info.webAddress
            shuttleText = info.shuttleText
            tagline = info.tagline
            shuttleBackground = info.menus.background(MenusConfig.shuttle)
        }
    }

    private func saveBackground(_ on: Bool) async {
        guard var info = session.system, info.menus.background(MenusConfig.shuttle) != on else { return }
        info.menus.backgrounds = (info.menus.backgrounds ?? [:]).merging([MenusConfig.shuttle: on]) { _, new in new }
        do {
            try await Board.saveMenus(info.menus)
            session.systemChanged(info)
            backgroundNote = "Saved."
        } catch {
            backgroundNote = Board.explain(error)
            shuttleBackground = !on
        }
    }

    private func bringOver() async {
        moving = true
        moveNote = nil
        do {
            let done = try await BoardMove.bringOver()
            if let key = session.myKey, let info = try await Board.systemInfo(myKey: key) {
                session.systemChanged(info)
                name = info.name
                sysopName = info.sysopName
                webAddress = info.webAddress
                shuttleText = info.shuttleText
                tagline = info.tagline
            }
            moveNote = "Brought over: " + done.joined(separator: "; ") + ". Pictures show at your next sign-in."
        } catch {
            moveNote = (error as? BoardMove.MoveError)?.errorDescription ?? Board.explain(error)
        }
        moving = false
    }

    private func save() async {
        guard var info = session.system else { return }
        working = true
        problem = nil
        note = nil
        info.name = name.trimmingCharacters(in: .whitespaces)
        info.sysopName = sysopName.trimmingCharacters(in: .whitespaces)
        info.webAddress = webAddress.trimmingCharacters(in: .whitespaces)
        info.shuttleText = shuttleText.trimmingCharacters(in: .whitespacesAndNewlines)
        info.tagline = tagline.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await Board.saveSystemInfo(info)
            session.systemChanged(info)
            note = "Saved."
        } catch {
            problem = Board.explain(error)
        }
        working = false
    }
}

/// One replaceable picture: what's up now, and the ways to change it. Saves on its own the moment one is picked.
/// REM: Photos or Files; Apple TV has neither, so it shows the picture only.
struct BoardImagePicker: View {
    let slot: BoardImageSlot
    @ObservedObject private var images = BoardImages.shared
    @State private var working = false
    @State private var note: String?
    @State private var choosingMedia = false
    #if !os(tvOS)
    @State private var photo: PhotosPickerItem?
    @State private var pickingFile = false
    #endif

    var body: some View {
        Section {
            BoardImageView(slot: slot)
                .frame(maxWidth: .infinity, maxHeight: slot == .hero ? 220 : 120)
            #if os(tvOS)
            Text("Change it from Rep Crew Accountability on an iPhone, iPad or Mac.").font(AppFont.body).foregroundStyle(.secondary)
            #else
            PhotosPicker(selection: $photo, matching: .images) {
                Text("Choose from Photos").font(AppFont.bodyBold)
            }
            .disabled(working)
            Button { pickingFile = true } label: {
                Text("Choose from Files").font(AppFont.bodyBold)
            }
            .disabled(working)
            #endif
            // REM: his media engine (2026-11-01): the board's own pictures come from System Media and Clip Art.
            Button { choosingMedia = true } label: {
                Text("Choose from Media Library").font(AppFont.bodyBold)
            }
            .disabled(working)
            if images.custom[slot] != nil {
                Button { Task { await clear() } } label: {
                    Text(slot.starterAsset == nil ? "Remove Picture" : "Use Rep Crew Accountability's \(slot.label) Again").font(AppFont.bodyBold)
                }
                .disabled(working)
            }
        } header: {
            Text(slot.label).font(AppFont.body)
        } footer: {
            if working {
                ProgressView()
            } else {
                Text(note ?? "\(slot.footer) Everyone on \(Client.place) sees it.").font(AppFont.body)
            }
        }
        .sheet(isPresented: $choosingMedia) {
            NavigationStack {
                MediaLibraryScreen(page: "Choose a Picture", libraries: [.system, .clipArt]) { data in
                    Task { await set(data) }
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
        #if !os(tvOS)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                photo = nil
                await set(data)
            }
        }
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let open = url.startAccessingSecurityScopedResource()
            let data = try? Data(contentsOf: url)
            if open { url.stopAccessingSecurityScopedResource() }
            Task { await set(data) }
        }
        #endif
    }

    private func set(_ picked: Data?) async {
        guard let picked, let data = BoardImages.prepared(picked) else {
            note = "That file isn't a picture Rep Crew Accountability can read."
            return
        }
        working = true
        note = nil
        do {
            try await Board.saveImage(slot, data)
            images.set(slot, data)
            note = "Saved. Everyone sees it at their next logon."
        } catch {
            note = Board.explain(error)
        }
        working = false
    }

    private func clear() async {
        working = true
        note = nil
        do {
            try await Board.clearImage(slot)
            images.set(slot, nil)
            note = slot.starterAsset == nil ? "Removed." : "Back to Rep Crew Accountability's \(slot.label.lowercased())."
        } catch {
            note = Board.explain(error)
        }
        working = false
    }
}
