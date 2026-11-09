//
//  ProfileLoader.swift
//  Legend
//
//  Opens a user's public page from just their caller key (a letter's sender, amber 100).
//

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
                if let found = try await Board.caller(key) { caller = found } else { problem = "This user isn't on the board anymore." }
            } catch {
                problem = Board.explain(error)
            }
        }
    }
}
