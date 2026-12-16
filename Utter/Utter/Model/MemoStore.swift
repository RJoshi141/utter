//
//  MemoStore.swift
//  Utter
//
//  Owns saved memos and the queue of Watch recordings waiting for review.
//

import Foundation
import Combine

final class MemoStore: ObservableObject {
    /// A Watch recording that has arrived on the phone and is waiting for review.
    struct Clip: Identifiable, Equatable {
        enum Status: Equatable { case transcribing, ready(String), failed }
        let url: URL
        let date: Date
        var status: Status
        var id: String { url.lastPathComponent }
    }

    /// The app's store, shared with Shortcuts actions.
    static let shared = MemoStore()

    @Published private(set) var memos: [VoiceMemo] = []
    @Published private(set) var clips: [Clip] = []

    static let memosKey = "utter_saved_memos"
    /// When false (default), Watch recordings are filed automatically with the guessed category.
    static let reviewWatchClipsKey = "reviewWatchClips"
    private static let processedKey = "utter_processed_recordings"

    private let defaults: UserDefaults
    private let folder: URL
    private let transcribe: (URL) async -> String?
    private var isTranscribing = false

    static var recordingsFolder: URL {
        URL.documentsDirectory.appendingPathComponent("utter-recordings", isDirectory: true)
    }

    init(
        defaults: UserDefaults = .standard,
        folder: URL = MemoStore.recordingsFolder,
        transcribe: @escaping (URL) async -> String? = { await SpeechManager.transcribeFile(at: $0) }
    ) {
        self.defaults = defaults
        self.folder = folder
        self.transcribe = transcribe
        load()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-seedDemo") && memos.isEmpty { seedDemo() }
        #endif
    }

    #if DEBUG
    /// Simulator-only sample data: launch with `-seedDemo` on an empty install.
    private func seedDemo() {
        let cal = Calendar.current
        let samples: [(String, Int, Int, Bool, Bool)] = [ // text, days ago, hour, done, from watch
            ("call mom about the weekend at 6pm", 0, 9, false, true),
            ("buy oat milk and coffee beans", 0, 8, true, true),
            ("what if utter had a weekly recap card", 0, 13, false, false),
            ("finish the portfolio case study", 1, 10, false, false),
            ("dentist appointment thursday at 3pm", 1, 18, false, true),
            ("that song in the cafe was by khruangbin", 1, 21, false, true),
            ("pick up laundry", 2, 9, true, true),
            ("idea: a widget that shows your streak", 2, 22, false, false),
            ("remind me to renew the passport", 3, 9, false, true),
            ("book flights for march", 5, 12, true, false),
            ("the light at golden hour on the bridge", 6, 19, false, true),
            ("need to fix the bike brakes", 8, 9, true, false),
        ]
        memos = samples.map { text, ago, hour, done, watch in
            let day = cal.date(byAdding: .day, value: -ago, to: cal.startOfDay(for: .now))!
            let date = cal.date(byAdding: .minute, value: hour * 60 + Int.random(in: 0..<50), to: day)!
            return VoiceMemo(text: text, category: Categorizer.category(for: text), date: date, isDone: done, fromWatch: watch)
        }
        save()
    }
    #endif

    // MARK: Memos

    func add(_ text: String, category: MemoCategory, fromWatch: Bool = false, due: Date? = nil, dueHasTime: Bool = true, alert: Int? = nil) {
        memos.insert(VoiceMemo(text: text, category: category, fromWatch: fromWatch, due: due, dueHasTime: dueHasTime, alert: alert), at: 0)
        save()
    }

    func update(_ memo: VoiceMemo) {
        guard let i = memos.firstIndex(where: { $0.id == memo.id }) else { return }
        memos[i] = memo
        save()
    }

    func toggleDone(_ memo: VoiceMemo) {
        guard let i = memos.firstIndex(where: { $0.id == memo.id }) else { return }
        memos[i].isDone.toggle()
        save()
    }

    func delete(_ memo: VoiceMemo) {
        memos.removeAll { $0.id == memo.id }
        save()
    }

    func apply(_ action: WatchAction) {
        guard let i = memos.firstIndex(where: { $0.id == action.id }) else { return }
        switch action {
        case .setDone(_, let done): memos[i].isDone = done
        case .delete: memos.remove(at: i)
        case .setCategory(_, let category): memos[i].category = category
        case .setDue(_, let due, let hasTime, let alert):
            memos[i].due = due
            memos[i].dueHasTime = hasTime
            memos[i].alert = alert
        }
        save()
    }

    func deleteDone() {
        memos.removeAll(where: \.isDone)
        save()
    }

    func count(of category: MemoCategory?) -> Int {
        guard let category else { return memos.count }
        return memos.reduce(0) { $0 + ($1.category == category ? 1 : 0) }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(memos) {
            defaults.set(data, forKey: Self.memosKey)
        }
    }

    private func load() {
        guard let data = defaults.data(forKey: Self.memosKey),
              let saved = try? JSONDecoder().decode([VoiceMemo].self, from: data) else { return }
        memos = saved.sorted { $0.date > $1.date }
    }

    // MARK: Watch recordings

    /// Picks up any recordings in the inbox folder that haven't been reviewed yet.
    func scanRecordings() {
        let processed = Set(defaults.stringArray(forKey: Self.processedKey) ?? [])
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: .skipsHiddenFiles
        ) else { return }

        for url in files where url.pathExtension.lowercased() == "m4a"
            && !processed.contains(url.lastPathComponent) {
            ingest(url)
        }
    }

    /// Queues a newly received recording for transcription.
    func ingest(_ url: URL) {
        guard !clips.contains(where: { $0.id == url.lastPathComponent }) else { return }
        // Already filed (e.g. delivered live, then again by a late file transfer).
        if (defaults.stringArray(forKey: Self.processedKey) ?? []).contains(url.lastPathComponent) {
            try? FileManager.default.removeItem(at: url)
            return
        }
        let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
            .contentModificationDate ?? .now
        clips.append(Clip(url: url, date: date, status: .transcribing))
        clips.sort { $0.date < $1.date }
        Task { await transcribeQueued() }
    }

    func retry(_ clip: Clip) {
        guard let i = clips.firstIndex(where: { $0.id == clip.id }) else { return }
        clips[i].status = .transcribing
        Task { await transcribeQueued() }
    }

    /// Removes a clip after it has been saved or tossed, and deletes its audio.
    func resolve(_ clip: Clip) {
        clips.removeAll { $0.id == clip.id }
        var processed = defaults.stringArray(forKey: Self.processedKey) ?? []
        processed.append(clip.id)
        defaults.set(Array(processed.suffix(500)), forKey: Self.processedKey)
        try? FileManager.default.removeItem(at: clip.url)
    }

    /// Transcribes queued clips one at a time.
    private func transcribeQueued() async {
        guard !isTranscribing else { return }
        isTranscribing = true
        defer { isTranscribing = false }

        while let next = clips.first(where: { $0.status == .transcribing }) {
            let text = await transcribe(next.url)?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let i = clips.firstIndex(where: { $0.id == next.id }) else { continue }
            guard let text, !text.isEmpty else {
                clips[i].status = .failed
                continue
            }
            if defaults.bool(forKey: Self.reviewWatchClipsKey) {
                clips[i].status = .ready(text)
            } else {
                add(text, category: Categorizer.category(for: text), fromWatch: true)
                resolve(clips[i])
            }
        }
    }
}
