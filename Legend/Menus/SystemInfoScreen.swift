//
//  SystemInfoScreen.swift
//  Legend
//
//  System Info: the board's name, the Sysop's name and the board's web address (Renegade's *P system
//  configuration, read by the MCI codes %BN, %SN and %BP). The Sysop's alone.
//  REM: his word, 2026-10-31: "the first menu i am going to focus on is the sysop menu" · "we are going touse legend
//  as my bbs name" · his MCI checklist note on %BP: "WEb address". Claude proposed this screen; his "yes".
//  REM: only the Sysop made the System record, so only the Sysop's save sticks in CloudKit.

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
    @State private var working = false
    @State private var note: String?
    @State private var problem: String?
    @ObservedObject private var hero = HeroImage.shared
    @State private var heroWorking = false
    @State private var heroNote: String?
    #if !os(tvOS)
    @State private var photo: PhotosPickerItem?
    @State private var pickingFile = false
    #endif

    var body: some View {
        MenuFrame(page: "System Info") {
            if !session.isSysop {
                Section { Text("Only the Sysop changes System Info.").font(AppFont.body) }
            } else {
                Section {
                    TextField("Board name", text: $name).font(AppFont.body).autocorrectionDisabled()
                } header: {
                    Text("Board name").font(AppFont.body)
                } footer: {
                    Text("Shown at the top of every screen, and on the Shuttle before anyone signs in.").font(AppFont.body)
                }
                Section {
                    TextField("Sysop name", text: $sysopName).font(AppFont.body).autocorrectionDisabled()
                } header: {
                    Text("Sysop name").font(AppFont.body)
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
                heroSection
                Section {
                    Button { Task { await save() } } label: {
                        HStack {
                            Text("Save System Info").font(AppFont.bodyBold)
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
        #if !os(tvOS)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                photo = nil
                await setHero(data)
            }
        }
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let open = url.startAccessingSecurityScopedResource()
            let data = try? Data(contentsOf: url)
            if open { url.stopAccessingSecurityScopedResource() }
            Task { await setHero(data) }
        }
        #endif
        .onAppear {
            guard let info = session.system else { return }
            name = info.name
            sysopName = info.sysopName
            webAddress = info.webAddress
        }
    }

    /// Hero Image: what's up now, and the ways to change it.
    /// REM: his word, 2026-10-31: the hero is "choosable by the sysop". Photos or Files; Apple TV has neither, so it shows only.
    @ViewBuilder private var heroSection: some View {
        Section {
            HeroView(maxHeight: 220)
            #if os(tvOS)
            Text("Change it from Legend on an iPhone, iPad or Mac.").font(AppFont.body).foregroundStyle(.secondary)
            #else
            PhotosPicker(selection: $photo, matching: .images) {
                Text("Choose from Photos").font(AppFont.bodyBold)
            }
            .disabled(heroWorking)
            Button { pickingFile = true } label: {
                Text("Choose from Files").font(AppFont.bodyBold)
            }
            .disabled(heroWorking)
            #endif
            if hero.custom != nil {
                Button { Task { await clearHero() } } label: {
                    Text("Use Legend's Shuttle Picture Again").font(AppFont.bodyBold)
                }
                .disabled(heroWorking)
            }
        } header: {
            Text("Hero Image").font(AppFont.body)
        } footer: {
            if heroWorking {
                ProgressView()
            } else {
                Text(heroNote ?? "Shown on the Shuttle Logon. Everyone on the board sees it.").font(AppFont.body)
            }
        }
    }

    private func setHero(_ picked: Data?) async {
        guard let picked, let data = HeroImage.prepared(picked) else {
            heroNote = "That file isn't a picture Legend can read."
            return
        }
        heroWorking = true
        heroNote = nil
        do {
            try await Board.saveHero(data)
            hero.set(data)
            heroNote = "Saved. Everyone sees the new hero at their next logon."
        } catch {
            heroNote = Board.explain(error)
        }
        heroWorking = false
    }

    private func clearHero() async {
        heroWorking = true
        heroNote = nil
        do {
            try await Board.clearHero()
            hero.set(nil)
            heroNote = "Back to Legend's shuttle picture."
        } catch {
            heroNote = Board.explain(error)
        }
        heroWorking = false
    }

    private func save() async {
        guard var info = session.system else { return }
        working = true
        problem = nil
        note = nil
        info.name = name.trimmingCharacters(in: .whitespaces)
        info.sysopName = sysopName.trimmingCharacters(in: .whitespaces)
        info.webAddress = webAddress.trimmingCharacters(in: .whitespaces)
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
