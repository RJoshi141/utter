//
//  WatchSync.swift
//  Utter
//
//  The tiny protocol between phone and watch. Mirrored in the Watch target — keep in sync.
//   phone → watch: application context {"memos": JSON [VoiceMemo]} (latest snapshot wins)
//   watch → phone: transferUserInfo {"action": ..., "id": ..., ...} (queued, delivered in order)
//

import Foundation

nonisolated enum WatchAction: Equatable, Sendable {
    case setDone(UUID, Bool)
    case delete(UUID)
    case setCategory(UUID, MemoCategory)
    /// A reminder's picked date and alert (minutes before); nil clears them.
    case setDue(UUID, Date?, hasTime: Bool, alert: Int?)

    var id: UUID {
        switch self {
        case .setDone(let id, _), .delete(let id), .setCategory(let id, _), .setDue(let id, _, _, _): id
        }
    }

    var userInfo: [String: Any] {
        switch self {
        case .setDone(let id, let done): ["action": "setDone", "id": id.uuidString, "done": done]
        case .delete(let id): ["action": "delete", "id": id.uuidString]
        case .setCategory(let id, let cat): ["action": "setCategory", "id": id.uuidString, "category": cat.rawValue]
        case .setDue(let id, let due, let hasTime, let alert):
            ["action": "setDue", "id": id.uuidString, "due": due?.timeIntervalSince1970 ?? -1, "hasTime": hasTime, "alert": alert ?? -1]
        }
    }

    init?(userInfo: [String: Any]) {
        guard let raw = userInfo["id"] as? String, let id = UUID(uuidString: raw) else { return nil }
        switch userInfo["action"] as? String {
        case "setDone": self = .setDone(id, userInfo["done"] as? Bool ?? true)
        case "delete": self = .delete(id)
        case "setCategory":
            guard let raw = userInfo["category"] as? String, let cat = MemoCategory(rawValue: raw) else { return nil }
            self = .setCategory(id, cat)
        case "setDue":
            let raw = userInfo["due"] as? Double ?? -1
            let alert = userInfo["alert"] as? Int ?? -1
            self = .setDue(id, raw < 0 ? nil : Date(timeIntervalSince1970: raw), hasTime: userInfo["hasTime"] as? Bool ?? true, alert: alert < 0 ? nil : alert)
        default: return nil
        }
    }
}

nonisolated enum MemoSnapshot {
    static let key = "memos"
    /// Keep the context small: the watch only needs recent history.
    static let limit = 200

    static func encode(_ memos: [VoiceMemo]) -> [String: Any] {
        let recent = Array(memos.sorted { $0.date > $1.date }.prefix(limit))
        guard let data = try? JSONEncoder().encode(recent) else { return [:] }
        return [key: data]
    }

    static func decode(_ context: [String: Any]) -> [VoiceMemo]? {
        guard let data = context[key] as? Data else { return nil }
        return try? JSONDecoder().decode([VoiceMemo].self, from: data)
    }
}

/// A recording sent as live messages while the phone is reachable: faster than a
/// file transfer, and confirmed piece by piece. Keys of each message dictionary.
nonisolated enum ClipMessage {
    static let name = "clipName"
    static let part = "clipPart"
    static let count = "clipCount"
    static let data = "clipData"
    /// Small enough to stay well under the WatchConnectivity message size limit.
    static let chunkSize = 32_000
}
