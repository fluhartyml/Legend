//
//  ContentFilter.swift
//  Legend
//
//  Apple's own on-device picture check (SensitiveContentAnalysis), ported from Rep Crew (2790b23, PhotoBoard.swift).
//  REM: A-269 (Legend checklist #59), his yes 2026-11-13 19:1x: add the Sensitive Content Analysis capability, check every
//  REM: picture on-device before it's posted — profile picture, banner, My Media, feed posts — and hide a flagged picture
//  REM: from others. Rep Crew features merge into Legend: "legend bbs is the tie breaker".
//  REM: Apple guideline 1.2 asks apps with user pictures for "a method for filtering objectionable material". The check only
//  REM: runs on a device where Sensitive Content Warning (or Communication Safety) is turned on — Apple's design, not
//  REM: something an app can switch on. Where it runs: a flagged picture can't be posted (Board's save functions throw), and
//  REM: a flagged picture someone else posted doesn't show (Board's read functions drop it), same as Rep Crew's board.
//  REM: Apple TV has no SensitiveContentAnalysis, so there nothing is flagged (and Apple TV can't upload pictures anyway).
//

import Foundation
#if canImport(SensitiveContentAnalysis)
import SensitiveContentAnalysis
#endif

enum ContentFilter {
    /// True when Apple's check on this device flags the picture. False when the check is off, unavailable, or can't read it.
    static func isSensitive(_ data: Data) async -> Bool {
        #if canImport(SensitiveContentAnalysis) && !os(tvOS) && !os(watchOS)
        let analyzer = SCSensitivityAnalyzer()
        guard analyzer.analysisPolicy != .disabled, let image = BoardImages.cgImage(from: data) else { return false }
        return (try? await analyzer.analyzeImage(image))?.isSensitive ?? false
        #else
        return false
        #endif
    }

    /// The picture, or nil when this device's check flags it (so it isn't shown).
    static func screened(_ data: Data?) async -> Data? {
        guard let data else { return nil }
        return await isSensitive(data) ? nil : data
    }

    /// Posts with any flagged picture taken out. The words stay; only the picture is hidden.
    static func screened(_ posts: [Board.Post]) async -> [Board.Post] {
        var out = posts
        for index in out.indices {
            if let image = out[index].image, await isSensitive(image) { out[index].image = nil }
        }
        return out
    }

    /// Throws before a flagged picture is posted, so nobody else ever gets it.
    static func check(_ data: Data) async throws {
        if await isSensitive(data) { throw Blocked() }
    }

    struct Blocked: LocalizedError {
        // REM: second person, no reason given (his rules); Board.explain shows this as-is.
        var errorDescription: String? { "This picture can't be posted. Choose another." }
    }
}
