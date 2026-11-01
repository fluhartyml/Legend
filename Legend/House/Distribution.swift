//
//  Distribution.swift
//  Legend
//
//  Is this an App Store copy, or one being tested (Xcode or TestFlight)?
//  REM: his word, 2026-10-31: the build line is "development but for distrobution i want that line to be a configurable
//  tag line or motto". Apple's AppTransaction says which store a copy came from: .production is the App Store;
//  .sandbox is TestFlight; Xcode builds are never App Store copies.

import Combine
import StoreKit

@MainActor
final class Distribution: ObservableObject {
    static let shared = Distribution()

    /// True only for a copy installed from the App Store. Starts false, so a test copy never hides its build.
    @Published private(set) var isAppStore = false

    private init() {
        #if !DEBUG
        Task { await check() }
        #endif
    }

    private func check() async {
        guard let result = try? await AppTransaction.shared else { return }
        switch result {
        case .verified(let transaction):
            isAppStore = transaction.environment == .production
        case .unverified:
            // REM: an App Store copy whose proof can't be checked still shows its build. When in doubt, the build shows.
            isAppStore = false
        }
    }
}
