//
//  ChallengeStoreGate.swift
//  Legend
//
//  The app's content with its challenge store, or a plain "Couldn't open your challenges" screen with Try Again.
//  REM: merge blueprint 0.8b (C-009): replaces ChallengeModels.swift's old fatalError, Legend's only hard crash call.
//

import SwiftData
import SwiftUI

struct ChallengeStoreGate<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var store = ChallengeStore.container
    @State private var tried = false

    var body: some View {
        if let store {
            content().modelContainer(store)
        } else {
            VStack(spacing: 20) {
                Image(systemName: "exclamationmark.icloud")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text("Couldn't open your challenges").font(AppFont.bodyBold)
                Text(tried ? "They still won't open. Restart your device, then try again." :
                        "Try again. If they still won't open, restart your device.")
                    .font(AppFont.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button {
                    store = ChallengeStore.reopen()
                    tried = true
                } label: {
                    Text("Try Again").font(AppFont.bodyBold)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel("Try again")
                #if !os(tvOS)
                .keyboardShortcut(.defaultAction)
                #endif
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
