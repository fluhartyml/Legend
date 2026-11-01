//
//  SystemInfoScreen.swift
//  Legend
//
//  System Info: the board's name, the Sysop's name and the board's web address (Renegade's *P system
//  configuration, read by the MCI codes %BN, %SN and %BP). The Sysop's alone.
//  REM: his word, 2026-10-31: "the first menu i am going to focus on is the sysop menu" · "we are going touse legend
//  as my bbs name" · his MCI checklist note on %BP: "WEb address". Claude proposed this screen; his "yes".
//  REM: only the Sysop made the System record, so only the Sysop's save sticks in CloudKit.

import SwiftUI

struct SystemInfoScreen: View {
    @EnvironmentObject private var session: Session
    @State private var name = ""
    @State private var sysopName = ""
    @State private var webAddress = ""
    @State private var working = false
    @State private var note: String?
    @State private var problem: String?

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
        .onAppear {
            guard let info = session.system else { return }
            name = info.name
            sysopName = info.sysopName
            webAddress = info.webAddress
        }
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
