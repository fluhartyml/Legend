//
//  OutsideLinks.swift
//  Legend
//
//  Leaving the app: the first time a web link would open outside Legend, ask; remember the answer.
//
//  REM: amber 289 (checklist #79, Rep Crew 0a5fe32). Settled 2026-11-08: Rep Crew's features merge into Legend. His Rep
//  REM: Crew word, 2026-10-29: "ask once and save as a rule". The first answer is kept and used from then on;
//  REM: Settings → Links Outside Legend changes it. Same three choices and words as Rep Crew.
//  REM: Which links: web links that leave Legend for a browser or YouTube (the Lobby's YouTube links, amber 283, and
//  REM: the Link Tree). Buttons that open your own Settings, Health, Mail, FaceTime or another BBS app are things you
//  REM: tapped to do on purpose, so they don't ask.
//
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

enum OutsideLinks {
    static let key = "outsideLinks"

    enum Rule: String, CaseIterable, Identifiable {
        case ask, open, never
        var id: String { rawValue }
        var title: String {
            switch self {
            case .ask: "Ask Me"
            case .open: "Always Open"
            case .never: "Never Open"
            }
        }
    }

    static var rule: Rule {
        get { Rule(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .ask }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }
}

#if !os(tvOS)
/// A link that leaves Legend, following your Links Outside Legend choice.
struct OutsideLink<Label: View>: View {
    let url: URL
    @ViewBuilder var label: Label
    @Environment(\.openURL) private var openURL
    @State private var asking = false
    @State private var blocked = false

    var body: some View {
        Button {
            switch OutsideLinks.rule {
            case .open: openURL(url)
            case .never: blocked = true
            case .ask: asking = true
            }
        } label: { label }
        .alert("Leave Rep Crew Accountability?", isPresented: $asking) {
            Button("Don't Open", role: .cancel) { OutsideLinks.rule = .never }
            Button("Open") {
                OutsideLinks.rule = .open
                openURL(url)
            }
        } message: {
            Text("This opens \(url.host ?? "a website") outside the app. Rep Crew Accountability remembers your answer; change it in Settings.")
        }
        .alert("Links outside Rep Crew Accountability are off", isPresented: $blocked) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Turn them on in Settings → Links Outside Rep Crew Accountability.")
        }
    }
}

/// Settings → Leaving the App.
struct OutsideLinksSection: View {
    @AppStorage(OutsideLinks.key) private var rule = OutsideLinks.Rule.ask.rawValue

    var body: some View {
        Section {
            Picker(selection: $rule) {
                ForEach(OutsideLinks.Rule.allCases) { Text($0.title).font(AppFont.body).tag($0.rawValue) }
            } label: {
                Text("Links Outside Rep Crew Accountability").font(AppFont.bodyBold)
            }
            .accessibilityIdentifier("outsideLinks")
        } header: {
            Text("Leaving the App").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
        } footer: {
            Text("What happens when a link would open a website or YouTube outside Rep Crew Accountability. Your first answer sets it.")
                .font(AppFont.body)
        }
    }
}
#endif
