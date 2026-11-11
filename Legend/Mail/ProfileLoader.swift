//
//  ProfileLoader.swift
//  Legend
//
//  Opens a user's public page from just their caller key (a letter's sender, amber 100).
//
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import SwiftUI

struct ProfileLoader: View {
    let key: String
    @State private var caller: Caller?
    @State private var problem: String?

    var body: some View {
        Group {
            if let caller {
                UserCard(caller: caller)
            } else if let problem {
                MenuFrame(page: "Profile") { Section { Text(problem).font(AppFont.body).foregroundStyle(.red) } }
            } else {
                ProgressView()
            }
        }
        .task {
            do {
                if let found = try await Board.caller(key) { caller = found } else { problem = "This crew member isn't in the crew anymore." }
            } catch {
                problem = Board.explain(error)
            }
        }
    }
}
