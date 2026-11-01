//
//  AccessRule.swift
//  Legend
//
//  One written ACS rule for anything a user can see or tap: menu commands and content alike.
//  Words: level 11 · zip 775 · a flag (G, AA) · and · or · not · ( ). Symbols work too: & | !
//  Example: level 11 and (G or AA) and not X. Empty = everyone.
//  zip 775 = a ZIP code starting 775 (1 to 5 digits). REM: his word, 2026-11-01: "the conference would probably be
//  based by zip code then survey question answer flag permissions". Only the first 5 digits ever count.
//  REM: his vision, 2026-11-01: "flags can be set by automations like a survey question answer and flags can use operators
//  like 'and', 'or', & 'not.'" · his example: a survey answer flags a user X (no mature subject matter), sensitive content
//  carries "not X", and an X user never sees it. · "yes content and commands both" · "you have to have a menu command to
//  click or tap anything isnt that content management?" · "build the acs rule expression for commands and content".
//  REM: "and", "or", "not" and "level" are words of the rule, so they can't be flag names.

import Foundation

struct AccessRule: Equatable {
    indirect enum Node: Equatable {
        case everyone
        case level(Int)
        case zip(String)
        case flag(String)
        case not(Node)
        case and(Node, Node)
        case or(Node, Node)
    }

    let node: Node

    /// Reads a rule. Throws a plain-words problem the Sysop sees under the box.
    init(_ text: String) throws {
        var parser = Parser(tokens: try Self.tokens(text))
        if parser.tokens.isEmpty { node = .everyone; return }
        node = try parser.or()
        if let extra = parser.peek { throw Problem("\"\(extra)\" doesn't belong there. Join parts with and / or.") }
    }

    /// The rule's problem in words, or nil when it reads.
    static func problem(_ text: String) -> String? {
        do { _ = try AccessRule(text); return nil } catch let problem as Problem { return problem.words } catch { return "Can't read this rule." }
    }

    /// Does someone with this level, these flags and this ZIP pass? An unreadable rule lets nobody in but the Sysop (fail safe).
    static func allows(_ text: String, level: Int, flags: Set<String>, zip: String? = nil) -> Bool {
        guard let rule = try? AccessRule(text) else { return false }
        return rule.allows(level: level, flags: flags, zip: zip)
    }

    func allows(level: Int, flags: Set<String>, zip: String? = nil) -> Bool {
        Self.evaluate(node, Who(level: level, flags: flags, zip: String((zip ?? "").prefix(5))))
    }

    private struct Who { let level: Int; let flags: Set<String>; let zip: String }

    private static func evaluate(_ node: Node, _ who: Who) -> Bool {
        switch node {
        case .everyone: return true
        case .level(let n): return who.level >= n
        // REM: no ZIP given = not in any ZIP's group.
        case .zip(let start): return !who.zip.isEmpty && who.zip.hasPrefix(start)
        case .flag(let f): return who.flags.contains(f)
        case .not(let inner): return !evaluate(inner, who)
        case .and(let a, let b): return evaluate(a, who) && evaluate(b, who)
        case .or(let a, let b): return evaluate(a, who) || evaluate(b, who)
        }
    }

    struct Problem: Error { let words: String; init(_ words: String) { self.words = words } }

    // MARK: Reading

    private static func tokens(_ text: String) throws -> [String] {
        var result: [String] = []
        var word = ""
        func flush() { if !word.isEmpty { result.append(word); word = "" } }
        for ch in text {
            if ch.isLetter || ch.isNumber {
                word.append(ch)
            } else if "()&|!".contains(ch) {
                flush()
                result.append(String(ch))
            } else if ch.isWhitespace || ch == "," {
                flush()
            } else {
                throw Problem("\"\(ch)\" isn't part of a rule. Use flags, level, zip, and, or, not, ( ).")
            }
        }
        flush()
        return result
    }

    private struct Parser {
        let tokens: [String]
        var at = 0

        var peek: String? { at < tokens.count ? tokens[at] : nil }
        private func isWord(_ token: String?, _ words: String...) -> Bool {
            guard let token else { return false }
            return words.contains(token.lowercased()) || words.contains(token)
        }

        mutating func or() throws -> Node {
            var left = try and()
            while isWord(peek, "or", "|") { at += 1; left = .or(left, try and()) }
            return left
        }

        mutating func and() throws -> Node {
            var left = try unary()
            while isWord(peek, "and", "&") { at += 1; left = .and(left, try unary()) }
            return left
        }

        mutating func unary() throws -> Node {
            if isWord(peek, "not", "!") { at += 1; return .not(try unary()) }
            return try primary()
        }

        mutating func primary() throws -> Node {
            guard let token = peek else { throw Problem("The rule ends too soon: add a flag, a level or a ( ).") }
            at += 1
            if token == "(" {
                let inner = try or()
                guard peek == ")" else { throw Problem("A ( is missing its ).") }
                at += 1
                return inner
            }
            if token.lowercased() == "level" {
                guard let number = peek.flatMap(Int.init), (0...255).contains(number) else {
                    throw Problem("level needs a number from 0 to 255, like level 11.")
                }
                at += 1
                return .level(number)
            }
            if token.lowercased() == "zip" {
                guard let digits = peek, (1...5).contains(digits.count), digits.allSatisfy(\.isASCIIDigit) else {
                    throw Problem("zip needs the start of a ZIP code, 1 to 5 digits, like zip 775.")
                }
                at += 1
                return .zip(digits)
            }
            if ["and", "or", "&", "|", ")"].contains(token.lowercased()) {
                throw Problem("\"\(token)\" needs a flag, a level or a ( before it.")
            }
            let flag = token.uppercased()
            guard SurveyFlag.isValid(flag) else {
                throw Problem("\"\(token)\" isn't a flag. Flags are 1 to 4 letters, like G or AA.")
            }
            return .flag(flag)
        }
    }
}

private extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}
