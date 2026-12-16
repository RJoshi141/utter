//
//  UtterTests.swift
//  UtterTests
//
//  Created by Ritika Joshi on 3/14/26.
//

import Foundation
import Testing
@testable import Utter

struct CategorizerTests {
    @Test(arguments: [
        ("call mom at 5pm", MemoCategory.reminder),
        ("remind me to water the plants tomorrow", .reminder),
        ("meeting with Sam on Monday", .reminder),
        ("remember to buy milk tomorrow", .reminder),
        ("buy milk", .todo),
        ("I need to finish the report", .todo),
        ("pick up the laundry", .todo),
        ("what if we made a game about cats", .idea),
        ("we should build an app for this", .idea),
        ("I am tired", .note),
        ("had a lovely walk by the water", .note),
        ("the meaning of life is at the beach", .note),
        ("", .note),
    ])
    func categorizes(text: String, expected: MemoCategory) {
        #expect(Categorizer.category(for: text) == expected)
    }

    @Test func handlesCurlyApostrophes() {
        #expect(Categorizer.category(for: "don\u{2019}t forget the keys") == .reminder)
    }
}

struct VoiceMemoCodingTests {
    @Test func decodesLegacyFormat() throws {
        let legacy = """
        [{"id":"3F2504E0-4F89-11D3-9A0C-0305E82C3301","text":"buy milk","category":"todo",
          "date":700000000,"isDone":true}]
        """.data(using: .utf8)!
        let memos = try JSONDecoder().decode([VoiceMemo].self, from: legacy)
        #expect(memos.count == 1)
        #expect(memos[0].category == .todo)
        #expect(memos[0].isDone)
        #expect(memos[0].fromWatch == false)
    }

    @Test func unknownCategoryFallsBackToNote() throws {
        let json = #"{"text":"hi","category":"memo"}"#.data(using: .utf8)!
        let memo = try JSONDecoder().decode(VoiceMemo.self, from: json)
        #expect(memo.category == .note)
    }

    @Test func roundTrips() throws {
        let memo = VoiceMemo(text: "an idea", category: .idea, fromWatch: true)
        let decoded = try JSONDecoder().decode(VoiceMemo.self, from: JSONEncoder().encode(memo))
        #expect(decoded == memo)
    }
}

@MainActor
struct MemoStoreTests {
    private func makeStore(transcript: String? = "pick up groceries", review: Bool = true) throws -> (MemoStore, URL) {
        let defaults = UserDefaults(suiteName: "utter-tests-\(UUID().uuidString)")!
        defaults.set(review, forKey: MemoStore.reviewWatchClipsKey)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = MemoStore(defaults: defaults, folder: folder) { _ in transcript }
        return (store, folder)
    }

    @Test func addToggleDelete() throws {
        let (store, _) = try makeStore()
        store.add("buy milk", category: .todo)
        #expect(store.count(of: .todo) == 1)
        store.toggleDone(store.memos[0])
        #expect(store.memos[0].isDone)
        store.delete(store.memos[0])
        #expect(store.memos.isEmpty)
    }

    @Test func scansTranscribesAndResolvesWatchClips() async throws {
        let (store, folder) = try makeStore()
        let file = folder.appendingPathComponent("utter-\(UUID().uuidString).m4a")
        try Data([0]).write(to: file)

        store.scanRecordings()
        #expect(store.clips.count == 1)

        for _ in 0..<50 where store.clips.first?.status == .transcribing {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(store.clips.first?.status == .ready("pick up groceries"))

        store.resolve(store.clips[0])
        #expect(store.clips.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: file.path))

        store.scanRecordings()
        #expect(store.clips.isEmpty)
    }

    @Test func autoFilesWatchClipsWhenReviewIsOff() async throws {
        let (store, folder) = try makeStore(review: false)
        let file = folder.appendingPathComponent("utter-auto.m4a")
        try Data([0]).write(to: file)
        store.scanRecordings()
        for _ in 0..<50 where !store.clips.isEmpty {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(store.clips.isEmpty)
        #expect(store.memos.first?.text == "pick up groceries")
        #expect(store.memos.first?.category == .todo)
        #expect(store.memos.first?.fromWatch == true)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func appliesWatchActions() throws {
        let (store, _) = try makeStore()
        store.add("buy milk", category: .todo)
        let id = store.memos[0].id
        store.apply(.setDone(id, true))
        #expect(store.memos[0].isDone)
        store.apply(.setCategory(id, .reminder))
        #expect(store.memos[0].category == .reminder)
        store.apply(.delete(id))
        #expect(store.memos.isEmpty)
    }

    @Test func emptyTranscriptMarksClipFailed() async throws {
        let (store, folder) = try makeStore(transcript: "  ")
        try Data([0]).write(to: folder.appendingPathComponent("utter-x.m4a"))
        store.scanRecordings()
        for _ in 0..<50 where store.clips.first?.status == .transcribing {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(store.clips.first?.status == .failed)
    }
}

struct MemoStatsTests {
    private let cal = Calendar(identifier: .gregorian)
    private var now: Date { cal.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 20))! }

    private func memo(daysAgo: Int, hour: Int = 9, _ category: MemoCategory = .note, done: Bool = false) -> VoiceMemo {
        let day = cal.date(byAdding: .day, value: -daysAgo, to: cal.startOfDay(for: now))!
        return VoiceMemo(text: "x", category: category, date: cal.date(byAdding: .hour, value: hour, to: day)!, isDone: done)
    }

    @Test func streakWeekAndShares() {
        let memos = [
            memo(daysAgo: 0, .todo), memo(daysAgo: 1, .todo, done: true), memo(daysAgo: 2, .idea),
            memo(daysAgo: 4, hour: 22), memo(daysAgo: 9),
        ]
        let stats = MemoStats(memos: memos, now: now, calendar: cal)
        #expect(stats.streak == 3)
        #expect(stats.longestStreak == 3)
        #expect(stats.week.count == 7)
        #expect(stats.week.last?.count == 1)
        #expect(stats.weekTotal == 4)
        #expect(stats.weekDelta == 3)
        #expect(stats.shares.first?.category == .todo)
        #expect(stats.busiestHour == 9)
        #expect(stats.doneCount == 1)
    }

    @Test func emptyTodayKeepsYesterdaysStreak() {
        let stats = MemoStats(memos: [memo(daysAgo: 1), memo(daysAgo: 2)], now: now, calendar: cal)
        #expect(stats.streak == 2)
    }

    @Test func noMemos() {
        let stats = MemoStats(memos: [], now: now, calendar: cal)
        #expect(stats.streak == 0)
        #expect(stats.busiestHour == nil)
        #expect(stats.weekTotal == 0)
    }
}

struct WatchSyncTests {
    @Test func actionsRoundTripThroughUserInfo() {
        let id = UUID()
        for action in [WatchAction.setDone(id, false), .delete(id), .setCategory(id, .idea)] {
            #expect(WatchAction(userInfo: action.userInfo) == action)
        }
        #expect(WatchAction(userInfo: ["action": "nope", "id": id.uuidString]) == nil)
    }

    @Test func snapshotRoundTrips() {
        let memos = [VoiceMemo(text: "a", category: .todo), VoiceMemo(text: "b", category: .idea)]
        #expect(MemoSnapshot.decode(MemoSnapshot.encode(memos))?.count == 2)
    }
}

struct ReminderDueTests {
    /// Monday Dec 14 2026, 6pm.
    let said: Date = {
        var c = DateComponents(year: 2026, month: 12, day: 14, hour: 18)
        c.calendar = .current
        return c.date!
    }()

    private func due(_ text: String) -> ReminderDue.Due? {
        ReminderDue.due(for: VoiceMemo(text: text, category: .reminder, date: said))
    }

    private func parts(_ date: Date) -> DateComponents {
        Calendar.current.dateComponents([.day, .hour, .minute], from: date)
    }

    @Test func tomorrowAtSpelledHour() throws {
        let d = try #require(due("remind me to call the dentist tomorrow at nine"))
        #expect(d.hasTime)
        #expect(parts(d.date).day == 15)
        #expect(parts(d.date).hour == 9)
    }

    @Test func weekdayCountsFromWhenSaid() throws {
        let d = try #require(due("dentist appointment thursday at 3pm"))
        #expect(parts(d.date).day == 17)
        #expect(parts(d.date).hour == 15)
    }

    @Test func timeOnlyRollsToNextDay() throws {
        let d = try #require(due("call mom at 5pm"))
        #expect(parts(d.date).day == 15) // 5pm already passed at 6pm
    }

    @Test func dayWithoutTime() throws {
        let d = try #require(due("renew the passport tomorrow"))
        #expect(!d.hasTime)
        #expect(parts(d.date).day == 15)
    }

    @Test func noDate() {
        #expect(due("remind me to renew the passport") == nil)
    }
}

struct PickedDueTests {
    @Test func pickedDateWinsOverWords() throws {
        let picked = Date(timeIntervalSince1970: 1_800_000_000)
        let memo = VoiceMemo(text: "call the dentist tomorrow at nine", category: .reminder, due: picked, dueHasTime: false)
        let due = try #require(ReminderDue.due(for: memo))
        #expect(due.date == picked)
        #expect(!due.hasTime)
    }

    @Test func setDueRoundTripsThroughUserInfo() {
        let id = UUID()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        for action in [WatchAction.setDue(id, date, hasTime: true, alert: 10), .setDue(id, nil, hasTime: false, alert: nil)] {
            #expect(WatchAction(userInfo: action.userInfo) == action)
        }
    }

    @Test func dueSurvivesCoding() throws {
        let memo = VoiceMemo(text: "x", category: .reminder, due: Date(timeIntervalSince1970: 1_800_000_000), dueHasTime: false)
        let back = try JSONDecoder().decode(VoiceMemo.self, from: JSONEncoder().encode(memo))
        #expect(back == memo)
    }
}
