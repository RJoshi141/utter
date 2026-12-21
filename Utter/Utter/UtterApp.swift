//
//  UtterApp.swift
//  Utter
//
//  Created by Ritika Joshi on 3/14/26.
//

import SwiftUI
import WatchConnectivity
import Combine

@main
struct UtterApp: App {
    @StateObject private var connectivityManager = PhoneConnectivityManager()

    init() {
        #if DEBUG
        // `-onboard YES|NO` seeds the stored flag once. (Passing `-hasOnboarded`
        // itself would pin it for the whole run, so "replay the intro" and
        // "start talking" couldn't change it.)
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-onboard"), i + 1 < args.count {
            UserDefaults.standard.set(args[i + 1].uppercased() == "YES", forKey: "hasOnboarded")
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(connectivityManager)
        }
    }
}

final class PhoneConnectivityManager: NSObject, ObservableObject, WCSessionDelegate {
    @Published var statusText = "Activating WatchConnectivity..."
    /// Emits the saved location of each recording received from the Watch.
    let receivedFiles = PassthroughSubject<URL, Never>()
    /// Emits edits made on the Watch (done, delete, category).
    let watchActions = PassthroughSubject<WatchAction, Never>()

    @Published private(set) var isPaired = false
    @Published private(set) var isWatchAppInstalled = false
    @Published private(set) var isReachable = false
    /// The newest memos, kept so they can be (re)sent whenever the Watch becomes available.
    private var latestMemos: [VoiceMemo]?

    /// Sends the latest memos to the Watch. Only the newest snapshot matters, so
    /// application context is the right channel. If the session isn't ready (not
    /// activated, or the Watch app isn't seen as installed yet), it's sent later
    /// from `refreshStatus`.
    func push(memos: [VoiceMemo]) {
        latestMemos = memos
        let session = WCSession.default
        guard WCSession.isSupported(), session.activationState == .activated,
              session.isPaired, session.isWatchAppInstalled else { return }
        try? session.updateApplicationContext(MemoSnapshot.encode(memos))
    }

    private func refreshStatus(_ session: WCSession) {
        isPaired = session.isPaired
        isWatchAppInstalled = session.isWatchAppInstalled
        isReachable = session.isReachable
        if let latestMemos { push(memos: latestMemos) }
    }

    override init() {
        super.init()
        if WCSession.isSupported() {
            let session = WCSession.default
            session.delegate = self
            session.activate()
        }
    }

    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        let message = error.map { "WCSession failed: \($0.localizedDescription)" } ?? "WCSession activated on iPhone"
        Task { @MainActor in
            self.statusText = message
            self.refreshStatus(session)
        }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.refreshStatus(session) }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in self.refreshStatus(session) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let action = WatchAction(userInfo: userInfo) else { return }
        Task { @MainActor in self.watchActions.send(action) }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        // Re-activate so a newly paired watch can connect.
        WCSession.default.activate()
    }

    /// Moves an incoming recording into Documents/utter-recordings/. This must happen
    /// before returning: the system deletes `file.fileURL` afterwards.
    /// Pieces of recordings arriving as live messages, by file name.
    nonisolated(unsafe) private var clipParts: [String: [Int: Data]] = [:]
    private let clipQueue = DispatchQueue(label: "utter.clip-assembly")

    nonisolated func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        guard let name = message[ClipMessage.name] as? String,
              let part = message[ClipMessage.part] as? Int,
              let count = message[ClipMessage.count] as? Int,
              let data = message[ClipMessage.data] as? Data else {
            replyHandler([:])
            return
        }
        clipQueue.sync {
            clipParts[name, default: [:]][part] = data
            guard let parts = clipParts[name], parts.count == count else { return }
            clipParts[name] = nil
            let whole = (0..<count).compactMap { parts[$0] }.reduce(Data(), +)
            let folder = URL.documentsDirectory.appendingPathComponent("utter-recordings", isDirectory: true)
            let destination = folder.appendingPathComponent(name)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if (try? whole.write(to: destination, options: .atomic)) != nil {
                Task { @MainActor in
                    self.statusText = "Saved: \(name)"
                    self.receivedFiles.send(destination)
                }
            }
        }
        replyHandler(["ok": true])
    }

    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        let name = (file.metadata?["name"] as? String) ?? file.fileURL.lastPathComponent
        let folder = URL.documentsDirectory.appendingPathComponent("utter-recordings", isDirectory: true)
        let destination = folder.appendingPathComponent(name)
        let fm = FileManager.default

        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            if fm.fileExists(atPath: destination.path) {
                try fm.removeItem(at: destination)
            }
            do {
                try fm.moveItem(at: file.fileURL, to: destination)
            } catch {
                try fm.copyItem(at: file.fileURL, to: destination)
            }
            Task { @MainActor in
                self.statusText = "Saved: \(name)"
                self.receivedFiles.send(destination)
            }
        } catch {
            let message = "Failed to save: \(error.localizedDescription)"
            Task { @MainActor in self.statusText = message }
        }
    }
}
