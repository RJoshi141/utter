//
//  MemoCategory.swift
//  Utter
//

import Foundation

nonisolated enum MemoCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case todo, reminder, idea, note

    var id: String { rawValue }

    /// Tolerant decoding: unknown or legacy values fall back to `.note`.
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = MemoCategory(rawValue: raw.lowercased()) ?? .note
    }
}
