//
//  Client.swift
//  Legend
//
//  Which app Legend is standing in for. While it is the Rep Crew client, the parts Rep Crew doesn't use are switched
//  off: nothing is deleted, and turning isRepCrew off brings every one of them back as Legend had it.
//
//  REM: GV-109, his word (Legend 177 TestFlight, 17:4x): "the rep crew app does not use the linchpin app so the shuttle
//  REM: menu and auto loh off need to be temporarily toggled off for this client". GV-102: "if you can turn off auto
//  REM: logout like a bank app does so with rep crew app only it can stay logged in". GV-108: "hidden for now they could
//  REM: be a media portal in the future" (Files). GV-110: the system network goes back in the Head Coach's menu after the
//  REM: client is done.

import Foundation

enum Client {
    /// True while Legend is the Rep Crew client (temporary, his GV-109).
    static let isRepCrew = true

    /// Rows switched off for the Rep Crew client, by menu and key: the linchpin Network and the Files Menu.
    static func hides(_ menu: MenuID, _ key: String) -> Bool {
        isRepCrew && ((menu == .home && (key == "network" || key == "files")) || key == "home/network" || key == "home/files")
    }

    /// Menus switched off for the Rep Crew client (nothing opens them while their rows are hidden).
    static func hides(_ menu: MenuID) -> Bool { isRepCrew && menu == .files }

    /// Rules switched off for the Rep Crew client in Security Levels.
    static func hides(_ command: Command) -> Bool { isRepCrew && (command == .network || command == .filesMenu) }

    /// "on the system" is Legend BBS wording; the Rep Crew client says "on the app" (his word 2026-11-11: "on the system
    /// sounds too scary and its only an app on their phones" · "that was a Legend BBS remnant").
    static var place: String { isRepCrew ? "the app" : "the system" }

    /// Logon steps on hold for the Rep Crew client. One-Liners run on Legend's cross-system Linchpin network, which Rep Crew
    /// doesn't use (GV-109). REM: his word 2026-11-11 08:5x on the 11 Pro: "the one liner may need to be put on hold for now".
    static func hides(_ step: LogonStep) -> Bool { isRepCrew && step == .oneLiners }

    /// The name iOS shows under the icon, in Settings and in Health, read from the bundle so directions never name the
    /// wrong app. REM: blueprint 8.2 (2026-11-27): "confirm Legend's name never shows" — hard-coded "Legend" in the Health
    /// and Notifications directions would be wrong once this code ships under Rep Crew's app ID.
    static var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "this app"
    }

    /// Rep Crew keeps you signed in between launches, with no Shuttle, until you choose Logoff (GV-102/109).
    static var staysSignedIn: Bool { isRepCrew }
}
