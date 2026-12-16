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
    /// When a reminder is for, if picked by hand. Otherwise it's read from the words.
    var due: Date?
    /// False when only a day was picked.
    var dueHasTime: Bool
    /// Minutes before `due` to alert (0 = at the time); nil = no alert.
    var alert: Int?

    init(
        id: UUID = UUID(),
        text: String,
        category: MemoCategory,
        date: Date = .now,
        isDone: Bool = false,
        fromWatch: Bool = false,
        due: Date? = nil,
        dueHasTime: Bool = true,
        alert: Int? = nil
    ) {
        self.id = id
        self.text = text
        self.category = category
        self.date = date
        self.isDone = isDone
        self.fromWatch = fromWatch
        self.due = due
        self.dueHasTime = dueHasTime
        self.alert = alert
    }

    private enum CodingKeys: String, CodingKey {
        case id, text, category, date, isDone, fromWatch, due, dueHasTime, alert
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
        due = try c.decodeIfPresent(Date.self, forKey: .due)
        dueHasTime = try c.decodeIfPresent(Bool.self, forKey: .dueHasTime) ?? true
        alert = try c.decodeIfPresent(Int.self, forKey: .alert)
    }
}
