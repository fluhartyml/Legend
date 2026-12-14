//
//  ValidationScreen.swift
//  Legend
//
//  The Sysop's validation (Renegade's *S): new callers waiting, one tap to validate each.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

struct ValidationScreen: View {
    @EnvironmentObject private var session: Session
    @State private var waiting: [Caller] = []
    @State private var loading = true
    @State private var working: String?
    @State private var problem: String?

    /// The caller's survey answers, question over answer. Shared by the tvOS list and the
    /// iPhone/Mac disclosure group so both read the same.
    @ViewBuilder
    private func surveyAnswers(_ answers: [SurveyAnswer]) -> some View {
        ForEach(answers, id: \.self) { answer in
            VStack(alignment: .leading, spacing: 2) {
                Text(answer.question).font(AppFont.body).foregroundStyle(.secondary)
                Text(answer.answer).font(AppFont.bodyBold)
            }
            .padding(.vertical, 2)
        }
    }

    var body: some View {
        MenuFrame(page: "Validation") {
            if !session.isSysop {
                Section { Text("Only the head coach can validate crew members.").font(AppFont.body) }
            } else if loading {
                Section { ProgressView() }
            } else if waiting.isEmpty && problem == nil {
                // REM: GV-124, his word: "Crew members".
                Section { EmptyLine("No new crew members waiting.", icon: "person.badge.shield.checkmark") }
            } else {
                Section {
                    ForEach(waiting) { caller in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(caller.handle).font(AppFont.bodyBold)
                                Text(session.realName(of: caller)).font(AppFont.body).foregroundStyle(.secondary)
                                if !caller.flags.isEmpty {
                                    Text("Flags \(caller.flags.joined(separator: " "))").font(AppFont.body).monospaced()
                                }
                                if !caller.answers.isEmpty {
                                    // REM: the survey's answers, for the Sysop to read before validating.
                                    // REM: tvOS has no DisclosureGroup, so the answers are always shown there.
                                    #if os(tvOS)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Survey answers").font(AppFont.bodyBold)
                                        surveyAnswers(caller.answers)
                                    }
                                    #else
                                    DisclosureGroup("Survey answers") {
                                        surveyAnswers(caller.answers)
                                    }
                                    .font(AppFont.body)
                                    #endif
                                }
                            }
                            Spacer()
                            if working == caller.id {
                                ProgressView()
                            } else {
                                Button("Validate") { Task { await validate(caller) } }
                                    .font(AppFont.bodyBold)
                                    .buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }
            if let problem {
                Section { Text(problem).font(AppFont.body).foregroundStyle(.red) }
            }
        }
        .refreshable { await load() }
        .task { await load(); await session.loadSealedNames() }
    }

    private func load() async {
        guard session.isSysop, let me = session.myKey else { loading = false; return }
        problem = nil
        do {
            let callers = try await Board.allCallers().filter { $0.id != me }
            let done = try await Board.validated(callers.map(\.id), sysop: me, myKey: me)
            waiting = callers.filter { !done.contains($0.id) }
        } catch {
            problem = Board.explain(error)
        }
        loading = false
    }

    private func validate(_ caller: Caller) async {
        working = caller.id
        do {
            try await Board.validate(caller.id)
            session.log("%UN validated \(caller.handle)")
            waiting.removeAll { $0.id == caller.id }
        } catch {
            problem = Board.explain(error)
        }
        working = nil
    }
}
