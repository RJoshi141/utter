//
//  MemoStats.swift
//  Utter
//
//  Pure usage numbers derived from memos. Shared by iPhone Insights and the Watch
//  stats page. Mirrored in the Watch target — keep in sync.
//

import Foundation

nonisolated struct MemoStats: Sendable {
    struct Day: Identifiable, Sendable {
        let date: Date
        let count: Int
        var id: Date { date }
    }

    struct Share: Identifiable, Sendable {
        let category: MemoCategory
        let count: Int
        var id: MemoCategory { category }
    }

    /// Memos per day for the 7 days ending today (oldest first).
    let week: [Day]
    let weekTotal: Int
    /// Change versus the previous 7 days.
    let weekDelta: Int
    /// Consecutive days with at least one memo, ending today (or yesterday, if today is still empty).
    let streak: Int
    let longestStreak: Int
    /// Category counts across all memos, largest first.
    let shares: [Share]
    /// Memos per hour of day (24 entries).
    let hours: [Int]
    let busiestHour: Int?
    let total: Int
    let doneCount: Int
    let fromWatchCount: Int

    init(memos: [VoiceMemo], now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let perDay = Dictionary(grouping: memos) { calendar.startOfDay(for: $0.date) }.mapValues(\.count)

        week = (0..<7).reversed().map { back in
            let day = calendar.date(byAdding: .day, value: -back, to: today)!
            return Day(date: day, count: perDay[day] ?? 0)
        }
        weekTotal = week.reduce(0) { $0 + $1.count }
        let previous = (7..<14).reduce(0) { sum, back in
            sum + (perDay[calendar.date(byAdding: .day, value: -back, to: today)!] ?? 0)
        }
        weekDelta = weekTotal - previous

        // Current streak: allow today to be empty without breaking it.
        var cursor = (perDay[today] ?? 0) > 0 ? today : calendar.date(byAdding: .day, value: -1, to: today)!
        var run = 0
        while (perDay[cursor] ?? 0) > 0 {
            run += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor)!
        }
        streak = run

        var longest = 0
        var current = 0
        var previousDay: Date?
        for day in perDay.keys.sorted() {
            if let previousDay, calendar.dateComponents([.day], from: previousDay, to: day).day == 1 {
                current += 1
            } else {
                current = 1
            }
            longest = max(longest, current)
            previousDay = day
        }
        longestStreak = longest

        var perCategory: [MemoCategory: Int] = [:]
        for memo in memos { perCategory[memo.category, default: 0] += 1 }
        let unsorted: [Share] = MemoCategory.allCases.map { Share(category: $0, count: perCategory[$0] ?? 0) }
        shares = unsorted.sorted { $0.count > $1.count }

        var hours = Array(repeating: 0, count: 24)
        for memo in memos { hours[calendar.component(.hour, from: memo.date)] += 1 }
        self.hours = hours
        let peak = hours.max() ?? 0
        busiestHour = peak > 0 ? hours.firstIndex(of: peak) : nil

        total = memos.count
        doneCount = memos.reduce(0) { $0 + ($1.isDone ? 1 : 0) }
        fromWatchCount = memos.reduce(0) { $0 + ($1.fromWatch ? 1 : 0) }
    }

    /// "9am", "12pm", "11pm"
    static func hourLabel(_ hour: Int) -> String {
        let h = hour % 12 == 0 ? 12 : hour % 12
        return "\(h)\(hour < 12 ? "am" : "pm")"
    }
}
