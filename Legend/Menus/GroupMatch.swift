//
//  GroupMatch.swift
//  Legend
//
//  Merge blueprint 5.5 (amber D-008, D-009): the matchmaking door.
//  REM: The survey-engine design: "the survey engine asks the questions and sets the flags, and a separate matchmaking
//  REM: door reads those flags". This is that door: a small reader, apart from the Survey module, that takes a person's
//  REM: flags and ZIP and lists groups, same ZIP first, then nearby, any number of Local Teams per ZIP (2026-10-26 thread).
//  REM: Michael 2026-10-26: "zip codes would also sort crew members to closer 'tribes'".
//  REM: Where a group's place comes from: a Legend group's rule ("zip 775", AccessRule.swift); a Rep Crew group has no
//  REM: rule, so its leader's own ZIP stands in. A group with neither is listed last, never hidden.
//  REM: "Nearby" = the same first three digits (one postal area). No distances, no maps, no location kept.
//  REM: 5.6 / SECURITY-AUDIT H4: flags and ZIP are written by the person, so this only SUGGESTS. Joining still goes
//  REM: through each group's own rule and the head coach's settings.
//

import SwiftUI

enum GroupMatch {
    enum Nearness: Int, Comparable {
        case sameZip, nearby, elsewhere
        static func < (a: Nearness, b: Nearness) -> Bool { a.rawValue < b.rawValue }
        var label: String? {
            switch self {
            case .sameZip: "Your ZIP"
            case .nearby: "Near you"
            case .elsewhere: nil
            }
        }
    }

    struct Match: Identifiable {
        let conference: Conference
        let nearness: Nearness
        /// How many of the person's flags the group's rule asks for.
        let sharedFlags: Int
        var id: UUID { conference.id }
    }

    /// The ZIP starts a rule names ("zip 775 and G" → ["775"]).
    static func zips(in rule: String) -> [String] {
        let words = rule.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return words.indices.compactMap { i in
            guard words[i] == "zip", i + 1 < words.count else { return nil }
            let digits = words[i + 1]
            return (1...5).contains(digits.count) && digits.allSatisfy(\.isNumber) ? digits : nil
        }
    }

    /// The flags a rule names ("G and not X" → G, X).
    static func flags(in rule: String) -> Set<String> {
        Set(rule.uppercased().split { !$0.isLetter }.map(String.init).filter(SurveyFlag.isValid))
    }

    static func nearness(of zip: String?, to places: [String]) -> Nearness {
        guard let mine = zip.map({ String($0.prefix(5)) }), mine.count == 5, !places.isEmpty else { return .elsewhere }
        if places.contains(where: { $0.count == 5 && $0 == mine }) { return .sameZip }
        if places.contains(where: { place in
            place.count >= 3 ? place.prefix(3) == mine.prefix(3) : mine.hasPrefix(place)
        }) { return .nearby }
        return .elsewhere
    }

    /// Groups the person isn't in and may join, ranked: same ZIP, then nearby, then the rest; within each, the groups
    /// whose rule asks for more of the person's flags first, then by name.
    static func rank(_ groups: [Conference], level: Int, flags: Set<String>, zip: String?,
                     leaderZips: [String: String], isIn: (Conference) -> Bool) -> [Match] {
        groups.compactMap { group -> Match? in
            guard !isIn(group) else { return nil }
            if !group.isRepCrewGroup, !AccessRule.allows(group.rule, level: level, flags: flags, zip: zip) { return nil }
            var places = zips(in: group.rule)
            if places.isEmpty, let leader = group.leaderID, let leaderZip = leaderZips[leader] { places = [String(leaderZip.prefix(5))] }
            return Match(conference: group, nearness: nearness(of: zip, to: places),
                         sharedFlags: Self.flags(in: group.rule).intersection(flags).count)
        }
        .sorted {
            if $0.nearness != $1.nearness { return $0.nearness < $1.nearness }
            if $0.sharedFlags != $1.sharedFlags { return $0.sharedFlags > $1.sharedFlags }
            return $0.conference.name.localizedCaseInsensitiveCompare($1.conference.name) == .orderedAscending
        }
    }
}

/// At the top of Find a Group: groups suggested from your ZIP and survey flags.
struct SuggestedGroupsSection: View {
    @EnvironmentObject private var session: Session
    @State private var leaderZips: [String: String] = [:]
    @State private var loaded = false

    private var matches: [GroupMatch.Match] {
        GroupMatch.rank(session.allGroups, level: session.level, flags: Set(session.flags), zip: session.me?.zip,
                        leaderZips: leaderZips, isIn: session.isIn)
    }

    var body: some View {
        if session.me?.zip != nil || !session.flags.isEmpty {
            Section {
                if !loaded {
                    ProgressView()
                } else if matches.isEmpty {
                    EmptyLine("No groups to suggest yet.", icon: "person.3")
                }
                ForEach(matches.prefix(10)) { match in
                    NavigationLink { ConferenceScreen(conference: match.conference) } label: {
                        HStack(spacing: 12) {
                            ConferenceAvatar(conference: match.conference, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(match.conference.name).font(AppFont.bodyBold).fontDesign(match.conference.fontChoice.design)
                                if let label = match.nearness.label {
                                    Text(label).font(AppFont.body).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            } header: {
                Text("Suggested for You").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                Text("Groups in your ZIP come first, then groups near you. Set your ZIP in Profile.").font(AppFont.body)
            }
            .task {
                // Rep Crew groups have no ZIP of their own: their leader's ZIP stands in.
                if let callers = try? await Board.allCallers() {
                    leaderZips = Dictionary(callers.compactMap { caller in caller.zip.map { (caller.id, $0) } },
                                            uniquingKeysWith: { first, _ in first })
                }
                loaded = true
            }
        }
    }
}
