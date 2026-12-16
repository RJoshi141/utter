//
//  UtterWatchApp.swift
//  UtterWatch Watch App
//
//  Created by Ritika Joshi on 3/14/26.
//

import SwiftUI
import WatchConnectivity
import Combine

@main
struct UtterWatch_Watch_AppApp: App {
    @StateObject private var connectivityManager = WatchConnectivityManager()

    init() { UtterFonts.register() }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(connectivityManager)
        }
    }
}

final class WatchConnectivityManager: NSObject, ObservableObject, WCSessionDelegate {
    enum TransferState: Equatable {
        case idle
        case sending
        /// Handed to the system; it will deliver when the phone is reachable.
        case queued
        case sent
        case failed
    }

    @Published private(set) var transferState: TransferState = .idle
    /// Memos synced from the phone (cached so the watch works offline).
    @Published private(set) var memos: [VoiceMemo] = []
    /// Recordings sent but not yet confirmed by the phone.
    @Published private(set) var outboxCount = 0
    private var queuedFallback: DispatchWorkItem?
    private static let cacheKey = "utter_watch_memos"

    override init() {
        super.init()
        if let data = UserDefaults.standard.data(forKey: Self.cacheKey),
           let cached = try? JSONDecoder().decode([VoiceMemo].self, from: data) {
            memos = cached
        }
        refreshOutboxCount()
        if WCSession.isSupported() {
            let session = WCSession.default
            session.delegate = self
            session.activate()
        }
    }

    /// Recordings the person chose to send. Anything here is delivered as soon as
    /// WatchConnectivity is ready, even after a relaunch; files are deleted once sent.
    static var outboxFolder: URL {
        URL.documentsDirectory.appendingPathComponent("outbox", isDirectory: true)
    }

    private var lastSent: URL?

    /// Moves the recording into the outbox and hands it to WatchConnectivity.
    /// Never drops a recording: if the session isn't ready, it waits in the outbox.
    func sendAudioFile(_ url: URL) {
        queuedFallback?.cancel()
        let fm = FileManager.default
        let destination = Self.outboxFolder.appendingPathComponent(url.lastPathComponent)
        do {
            try fm.createDirectory(at: Self.outboxFolder, withIntermediateDirectories: true)
            if url.standardizedFileURL != destination.standardizedFileURL {
                if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
                try fm.moveItem(at: url, to: destination)
            }
        } catch {
            transferState = .failed
            return
        }
        lastSent = destination
        refreshOutboxCount()

        let session = WCSession.default
        guard WCSession.isSupported(), session.activationState == .activated else {
            // Not connected yet: it stays in the outbox and goes out on activation.
            transferState = .queued
            if WCSession.isSupported() { session.activate() }
            return
        }

        transferState = session.isReachable ? .sending : .queued
        if session.isReachable {
            // Phone's right there: send it live, falling back to a file transfer.
            sendDirect(destination)
        } else {
            transfer(destination)
        }

        // If the phone doesn't confirm quickly, tell the person it's queued.
        let fallback = DispatchWorkItem { [weak self] in
            if self?.transferState == .sending { self?.transferState = .queued }
        }
        queuedFallback = fallback
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: fallback)
    }

    /// Applies an edit locally right away, then queues it for the phone.
    func perform(_ action: WatchAction) {
        if let i = memos.firstIndex(where: { $0.id == action.id }) {
            switch action {
            case .setDone(_, let done): memos[i].isDone = done
            case .delete: memos.remove(at: i)
            case .setCategory(_, let category): memos[i].category = category
            case .setDue(_, let due, let hasTime, let alert):
                memos[i].due = due
                memos[i].dueHasTime = hasTime
                memos[i].alert = alert
            }
            cache()
        }
        guard WCSession.isSupported() else { return }
        WCSession.default.transferUserInfo(action.userInfo)
    }

    private func receive(_ context: [String: Any]) {
        guard let incoming = MemoSnapshot.decode(context) else { return }
        memos = incoming
        cache()
    }

    private func cache() {
        if let data = try? JSONEncoder().encode(memos) {
            UserDefaults.standard.set(data, forKey: Self.cacheKey)
        }
    }

    private func refreshOutboxCount() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: Self.outboxFolder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        )) ?? []
        outboxCount = files.filter { $0.pathExtension == "m4a" }.count
    }

    func retry() {
        if let lastSent { sendAudioFile(lastSent) }
    }

    func reset() {
        queuedFallback?.cancel()
        transferState = .idle
    }

    /// Sends the recording as a series of messages, each confirmed by the phone.
    /// On any failure it falls back to the queued file transfer.
    private func sendDirect(_ url: URL) {
        guard let data = try? Data(contentsOf: url), !data.isEmpty else { transfer(url); return }
        let name = url.lastPathComponent
        let size = ClipMessage.chunkSize
        let parts = stride(from: 0, to: data.count, by: size).map {
            data.subdata(in: $0..<min($0 + size, data.count))
        }

        func send(_ index: Int) {
            let message: [String: Any] = [
                ClipMessage.name: name,
                ClipMessage.part: index,
                ClipMessage.count: parts.count,
                ClipMessage.data: parts[index],
            ]
            WCSession.default.sendMessage(message, replyHandler: { _ in
                Task { @MainActor in
                    if index + 1 < parts.count {
                        send(index + 1)
                    } else {
                        self.delivered(url)
                    }
                }
            }, errorHandler: { _ in
                Task { @MainActor in self.transfer(url) }
            })
        }
        send(0)
    }

    /// The phone has the recording: clear it from the outbox.
    private func delivered(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
        refreshOutboxCount()
        queuedFallback?.cancel()
        if transferState == .sending || transferState == .queued {
            transferState = .sent
        }
    }

    private func transfer(_ url: URL) {
        WCSession.default.transferFile(url, metadata: ["type": "audio", "name": url.lastPathComponent])
    }

    /// Sends everything still waiting in the outbox that isn't already in flight.
    private func flushOutbox() {
        let session = WCSession.default
        guard session.activationState == .activated,
              let files = try? FileManager.default.contentsOfDirectory(
                at: Self.outboxFolder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
              ) else { return }
        let inFlight = Set(session.outstandingFileTransfers.map { $0.file.fileURL.lastPathComponent })
        for file in files where file.pathExtension == "m4a" && !inFlight.contains(file.lastPathComponent) {
            transfer(file)
        }
    }

    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        guard activationState == .activated else { return }
        let context = session.receivedApplicationContext
        Task { @MainActor in
            self.receive(context)
            self.flushOutbox()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in self.receive(applicationContext) }
    }

    nonisolated func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        let url = fileTransfer.file.fileURL
        let failed = error != nil
        Task { @MainActor in
            if failed {
                if self.transferState == .sending { self.transferState = .failed }
            } else {
                try? FileManager.default.removeItem(at: url)
                self.refreshOutboxCount()
                if self.transferState == .sending || self.transferState == .queued {
                    self.queuedFallback?.cancel()
                    self.transferState = .sent
                }
            }
        }
    }
}
