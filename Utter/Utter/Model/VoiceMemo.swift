//
//  VoiceMemo.swift
//  Utter
//
//  Created by Ritika Joshi on 3/15/26.
//

import Foundation

nonisolated struct VoiceMemo: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var text: String
    var category: MemoCategory
    var date: Date
    var isDone: Bool
    var fromWatch: Bool

    init(
        id: UUID = UUID(),
        text: String,
        category: MemoCategory,
        date: Date = .now,
        isDone: Bool = false,
        fromWatch: Bool = false
    ) {
        self.id = id
        self.text = text
        self.category = category
        self.date = date
        self.isDone = isDone
        self.fromWatch = fromWatch
    }

    private enum CodingKeys: String, CodingKey {
        case id, text, category, date, isDone, fromWatch
    }

    /// Backward compatible with memos saved by earlier versions (no `fromWatch`, string categories).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        text = try c.decode(String.self, forKey: .text)
        category = try c.decodeIfPresent(MemoCategory.self, forKey: .category) ?? .note
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? .now
        isDone = try c.decodeIfPresent(Bool.self, forKey: .isDone) ?? false
        fromWatch = try c.decodeIfPresent(Bool.self, forKey: .fromWatch) ?? false
    }
}
