//
//  Categorizer.swift
//  Utter
//
//  Keyword scoring with whole-word matching. Each category adds up weighted
//  hits; the highest score wins, ties go reminder > todo > idea, and no hits
//  at all means a note.
//

import Foundation

nonisolated enum Categorizer {
    private struct Rule {
        let category: MemoCategory
        let weight: Int
        let regex: NSRegularExpression
    }

    private static func words(_ list: [String]) -> String {
        "\\b(?:" + list.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|") + ")\\b"
    }

    private static func rule(_ category: MemoCategory, _ weight: Int, _ pattern: String) -> Rule {
        // Patterns are static and known-good.
        Rule(category: category, weight: weight, regex: try! NSRegularExpression(pattern: pattern))
    }

    private static let rules: [Rule] = [
        // Reminder
        rule(.reminder, 2, words(["remind me", "remember to", "don't forget", "do not forget", "reminder"])),
        rule(.reminder, 2, "\\b\\d{1,2}(?::\\d{2})?\\s?(?:am|pm|a\\.m\\.|p\\.m\\.)"),
        rule(.reminder, 1, "\\bat \\d{1,2}\\b"),
        rule(.reminder, 1, words([
            "tomorrow", "tonight", "next week", "next month", "this evening", "this morning",
            "this afternoon", "later today", "monday", "tuesday", "wednesday", "thursday",
            "friday", "saturday", "sunday", "call", "text", "appointment", "meeting",
            "deadline", "birthday", "noon", "midnight", "o'clock",
        ])),
        // Todo
        rule(.todo, 2, words(["need to", "have to", "gotta", "must", "to do", "todo"])),
        rule(.todo, 1, words([
            "buy", "pick up", "bring", "grab", "get", "finish", "complete", "clean", "fix",
            "pay", "send", "book", "order", "return", "laundry", "shopping", "groceries", "dishes",
        ])),
        // Idea
        rule(.idea, 2, words(["idea", "what if", "brainstorm", "concept", "imagine"])),
        rule(.idea, 1, words([
            "build", "maybe we", "could we", "we should", "app", "startup", "invent",
            "design", "story", "pitch",
        ])),
    ]

    static func category(for text: String) -> MemoCategory {
        let s = text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        guard !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .note }

        let range = NSRange(s.startIndex..., in: s)
        var scores: [MemoCategory: Int] = [:]
        for rule in rules {
            let hits = rule.regex.numberOfMatches(in: s, range: range)
            if hits > 0 { scores[rule.category, default: 0] += hits * rule.weight }
        }

        // `max(by:)` keeps the first of equal maxima, so this order is the tie-break.
        let best = [MemoCategory.reminder, .todo, .idea].max { (scores[$0] ?? 0) < (scores[$1] ?? 0) }!
        return (scores[best] ?? 0) > 0 ? best : .note
    }
}
