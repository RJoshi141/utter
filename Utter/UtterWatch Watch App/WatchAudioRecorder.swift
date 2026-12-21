//
//  WatchAudioRecorder.swift
//  Utter
//
//  Created by Ritika Joshi on 3/15/26.
//

import Foundation
import AVFoundation
import Combine
import SwiftUI

final class WatchAudioRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    static let levelCount = 16

    @Published private(set) var isRecording = false
    @Published private(set) var lastRecordingURL: URL?
    @Published private(set) var lastDuration: TimeInterval = 0
    /// Rolling loudness buffer, 0 (silent) ... 1 (loud).
    @Published private(set) var levels: [CGFloat] = Array(repeating: 0, count: levelCount)
    /// Every loudness sample of the last recording, for drawing its voiceprint.
    private(set) var history: [CGFloat] = []
    @Published private(set) var isPlaying = false
    @Published private(set) var playbackProgress: Double = 0

    private var audioRecorder: AVAudioRecorder?
    private var audioPlayer: AVAudioPlayer?
    private var meterTimer: Timer?
    private var progressTimer: Timer?

    /// Unsent recordings under review. Kept apart from the outbox so nothing
    /// is sent before the person taps send.
    static var draftsFolder: URL {
        URL.documentsDirectory.appendingPathComponent("drafts", isDirectory: true)
    }

    #if DEBUG
    /// Simulator screenshots: a made-up recording to review.
    func loadPreview() {
        history = (0..<120).map { i -> CGFloat in
            let x = Double(i)
            let wave: Double = sin(x * 0.35) * sin(x * 0.07)
            return CGFloat(max(0.05, 0.5 + 0.35 * wave))
        }
        lastDuration = 6
        playbackProgress = 0.4
    }
    #endif

    // MARK: Recording

    func startRecording() throws {
        stopPlayback()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default)
        try session.setActive(true)

        try FileManager.default.createDirectory(at: Self.draftsFolder, withIntermediateDirectories: true)
        let url = Self.draftsFolder.appendingPathComponent("utter-\(UUID().uuidString).m4a")

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 12000,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]

        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.delegate = self
        recorder.isMeteringEnabled = true
        recorder.prepareToRecord()
        recorder.record()

        audioRecorder = recorder
        history = []
        lastRecordingURL = url
        isRecording = true
        startMetering()
    }

    func stopRecording() {
        meterTimer?.invalidate()
        meterTimer = nil
        lastDuration = audioRecorder?.currentTime ?? 0
        audioRecorder?.stop()
        audioRecorder = nil
        isRecording = false
        levels = Array(repeating: 0, count: Self.levelCount)
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    func deleteLastRecording() {
        stopPlayback()
        audioPlayer = nil
        guard let url = lastRecordingURL else { return }
        try? FileManager.default.removeItem(at: url)
        lastRecordingURL = nil
    }

    private func startMetering() {
        meterTimer?.invalidate()
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let recorder = self.audioRecorder, recorder.isRecording else { return }
                recorder.updateMeters()
                let power = recorder.averagePower(forChannel: 0)
                // -50 dB ... -10 dB → 0 ... 1
                let level = CGFloat(min(max((power + 50) / 40, 0), 1))
                self.levels.removeFirst()
                self.levels.append(level)
                self.history.append(level)
            }
        }
    }

    // MARK: Playback

    func togglePlayback() {
        if isPlaying {
            audioPlayer?.pause()
            isPlaying = false
            progressTimer?.invalidate()
            return
        }
        guard let url = lastRecordingURL else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            if audioPlayer?.url != url {
                audioPlayer = try AVAudioPlayer(contentsOf: url)
                audioPlayer?.delegate = self
                audioPlayer?.prepareToPlay()
            }
            isPlaying = audioPlayer?.play() ?? false
            if isPlaying { startProgressUpdates() }
        } catch {
            print("Failed to play recording: \(error.localizedDescription)")
        }
    }

    func stopPlayback() {
        audioPlayer?.stop()
        audioPlayer?.currentTime = 0
        isPlaying = false
        playbackProgress = 0
        progressTimer?.invalidate()
    }

    private func startProgressUpdates() {
        progressTimer?.invalidate()
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let player = self.audioPlayer, player.duration > 0 else { return }
                self.playbackProgress = player.currentTime / player.duration
            }
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.isPlaying = false
            self.playbackProgress = 0
            self.progressTimer?.invalidate()
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in self.isPlaying = false }
    }
}
