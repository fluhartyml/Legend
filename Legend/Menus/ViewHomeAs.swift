//
//  ViewHomeAs.swift
//  Legend
//
//  Sysop Menu → View Home As: the Sysop tries the board at any range's level.
//
//  REM: amber 270 (checklist #60, Rep Crew ef67416). Settled 2026-11-08: Rep Crew's features merge into Legend. His Rep
//  REM: Crew word, 2026-10-25: "as head coach i need to temporarily pretend to be at each defines crew level so i can shake
//  REM: down each access level as if i were a new user or a crew leader".
//  REM: Rep Crew's "eight Home screens, one per range" and "0–10 read only" are already Legend's own way (the tie breaker):
//  REM: the Main Menu shows only the rows a level passes (Security Levels), and posting starts at 11. So the piece that
//  REM: comes over is View Home As. While it's on, every level check (Session.can / passes) answers for that level with no
//  REM: flags, and the Sysop Menu drops away; the bar at the top of the Main Menu ends it. Memory only: logging off or
//  REM: quitting ends it too.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

struct ViewHomeAsScreen: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss

    /// Every range but the Sysop's own, low to high, by the name in the Security Levels table.
    private var bands: [AccessBand] {
        session.table.bands.filter { $0.low < Earned.sysop }.sorted { $0.low < $1.low }
    }

    var body: some View {
        MenuFrame(page: "View Home As") {
            Section {
                ForEach(bands, id: \.low) { band in
                    Button {
                        session.viewHome(as: band.low)
                        dismiss()
                    } label: {
                        MenuRow(title: "\(band.name) · \(band.low)", icon: "eye.fill")
                    }
                    .accessibilityLabel(band.name)
                }
            } footer: {
                Text("The app acts as if you were at that level, with no flags, until you stop. The bar at the top of the Main Menu stops it, and so does logging off.")
                    .font(AppFont.body)
            }
        }
    }
}

/// The bar at the top of the Main Menu while the Sysop is viewing as another level.
struct ViewingAsBar: View {
    @EnvironmentObject private var session: Session

    var body: some View {
        if let level = session.viewAsLevel {
            Section {
                Text("Viewing as \(session.table.name(for: level)) · \(level)").font(AppFont.bodyBold)
                Button { session.viewHome(as: nil) } label: {
                    Label("Stop Viewing As", systemImage: "eye.slash.fill").font(AppFont.bodyBold)
                }
                .accessibilityIdentifier("stopViewingAs")
            }
        }
    }
}
