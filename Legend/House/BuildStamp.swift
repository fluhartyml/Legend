//
//  BuildStamp.swift
//  Legend
//
//  ⚠️ THE VALUES BELOW ARE REWRITTEN BY `Scripts/stamp-build.sh`. Do not hand-edit them.
//  REM: his standing order: every build that reaches his devices carries its commit number, shown in the app.

import Foundation

enum BuildStamp {
    static let commit = "9b5c73c"
    static let branch = "main"
    static let built = "2026-12-14 01:39"

    static var number: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    }
}
