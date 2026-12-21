//
//  SpeechManager.swift
//  Utter
//
//  Created by Ritika Joshi on 3/15/26.
//

import Foundation
import Speech
import AVFoundation
import Combine

final class SpeechManager: NSObject, ObservableObject {
    enum Readiness { case ready, undetermined, denied }

    static let levelCount = 16

    @Published var transcript = ""
    @Published private(set) var isRecording = false
    /// Rolling loudness buffer, 0 (silent) ... 1 (loud). Not published: the mic
    /// ticks ~45 times a second, and republishing the manager that often re-renders
    /// every screen that holds it. Views that move with the voice watch `meter`.
    private(set) var levels: [CGFloat] = Array(repeating: 0, count: levelCount)
    /// The smoothed voice level, for the orb, aura, rings and waves only.
    let meter = VoiceLevel()

    private let recognizer = SpeechManager.makeRecognizer()
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var session = 0
    private var finishHandler: ((String) -> Void)?
    private var finishTimeout: DispatchWorkItem?

    /// The speech recognizer for the person's language.
    ///
    /// In the Simulator, the US English on-device model is packaged in a form
    /// the Simulator can't load ("Failed to initialize recognizer"), and a
    /// recognizer that finds a local model never falls back to Apple's online
    /// recognition. Canadian English has no local model there, so it always goes
    /// online, and it spells the American way. Devices are unaffected.
    nonisolated static func makeRecognizer() -> SFSpeechRecognizer? {
        #if targetEnvironment(simulator)
        SFSpeechRecognizer(locale: Locale(identifier: "en-CA"))
        #else
        SFSpeechRecognizer()
        #endif
    }

    /// Simulator recognizers report themselves unavailable while working fine online.
    nonisolated private static var trustsAvailability: Bool {
        #if targetEnvironment(simulator)
        false
        #else
        true
        #endif
    }

    // MARK: Permissions

    var readiness: Readiness {
        let mic = AVAudioApplication.shared.recordPermission
        let speech = SFSpeechRecognizer.authorizationStatus()
        if mic == .denied || speech == .denied || speech == .restricted { return .denied }
        if mic == .granted && speech == .authorized { return .ready }
        return .undetermined
    }

    func requestPermissions() {
        SFSpeechRecognizer.requestAuthorization { _ in }
        AVAudioApplication.requestRecordPermission { _ in }
    }

    nonisolated static func ensureSpeechAuthorized() async -> Bool {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: return true
        case .notDetermined:
            return await withCheckedContinuation { cont in
                SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0 == .authorized) }
            }
        default: return false
        }
    }

    // MARK: Live recording

    func startRecording() throws {
        guard !isRecording else { return }
        cancelPendingFinish()
        task?.cancel()
        task = nil
        transcript = ""
        session += 1
        let current = session

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        self.request = request

        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audio.setActive(true, options: .notifyOthersOnDeactivation)

            task = recognizer?.recognitionTask(with: request) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let isFinal = result?.isFinal ?? false
                let failed = error != nil
                Task { @MainActor in
                    self?.handleResult(text: text, isFinal: isFinal, failed: failed, session: current)
                }
            }

            let input = audioEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                request.append(buffer)
                let level = SpeechManager.level(of: buffer)
                let hz = level > 0.15 ? SpeechManager.pitch(of: buffer) : nil
                Task { @MainActor in self?.push(level: level, hz: hz, session: current) }
            }

            audioEngine.prepare()
            try audioEngine.start()
            isRecording = true
        } catch {
            teardownAudio()
            task?.cancel()
            task = nil
            self.request = nil
            throw error
        }
    }

    /// Stops listening and calls `completion` with the final transcript once the
    /// recognizer delivers it (or after a short timeout), so trailing words aren't lost.
    func stopRecording(completion: ((String) -> Void)? = nil) {
        guard isRecording else {
            completion?(transcript)
            return
        }
        teardownAudio()
        request?.endAudio()
        finishHandler = completion
        let timeout = DispatchWorkItem { [weak self] in self?.completeFinish() }
        finishTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: timeout)
    }

    /// Abandons the current recording without delivering a transcript.
    func cancel() {
        session += 1
        teardownAudio()
        cancelPendingFinish()
        task?.cancel()
        task = nil
        request = nil
        transcript = ""
    }

    private func handleResult(text: String?, isFinal: Bool, failed: Bool, session: Int) {
        guard session == self.session else { return }
        if let text, !text.isEmpty { transcript = text }
        // If the recognizer fails mid-hold (e.g. its model isn't available), keep
        // the mic running so the person's hold still feels alive; the review
        // sheet then asks them to type it instead.
        if failed && isRecording { return }
        if isFinal || failed { completeFinish() }
    }

    private func push(level: CGFloat, hz: Float?, session: Int) {
        guard session == self.session, isRecording else { return }
        levels.removeFirst()
        levels.append(level)
        meter.push(level, hz: hz)
    }

    private func completeFinish() {
        finishTimeout?.cancel()
        finishTimeout = nil
        guard let handler = finishHandler else { return }
        finishHandler = nil
        task = nil
        request = nil
        handler(transcript)
    }

    private func cancelPendingFinish() {
        finishTimeout?.cancel()
        finishTimeout = nil
        finishHandler = nil
    }

    private func teardownAudio() {
        if audioEngine.isRunning { audioEngine.stop() }
        audioEngine.inputNode.removeTap(onBus: 0)
        isRecording = false
        levels = Array(repeating: 0, count: Self.levelCount)
        meter.reset()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// The voice's fundamental pitch in Hz, or nil if the buffer isn't voiced.
    /// Normalised autocorrelation on a 4× downsampled copy (~12 kHz), looking
    /// for a period between 70 and 400 Hz. Cheap enough for the audio thread.
    nonisolated private static func pitch(of buffer: AVAudioPCMBuffer) -> Float? {
        guard let data = buffer.floatChannelData?[0] else { return nil }
        let n = Int(buffer.frameLength), step = 4, m = n / step
        guard m >= 128 else { return nil }
        var x = [Float](repeating: 0, count: m)
        for i in 0..<m {
            var s: Float = 0
            for j in 0..<step { s += data[i * step + j] }
            x[i] = s / Float(step)
        }
        let fs = Float(buffer.format.sampleRate) / Float(step)
        let minLag = max(2, Int(fs / 400)), maxLag = min(m * 2 / 3, Int(fs / 70))
        guard maxLag > minLag else { return nil }
        var best: Float = 0, bestLag = 0
        for lag in minLag...maxLag {
            var xy: Float = 0, xx: Float = 0, yy: Float = 0
            for i in 0..<(m - lag) {
                let a = x[i], b = x[i + lag]
                xy += a * b; xx += a * a; yy += b * b
            }
            guard xx > 0, yy > 0 else { continue }
            let r = xy / (xx * yy).squareRoot()
            if r > best { best = r; bestLag = lag }
        }
        return best > 0.55 && bestLag > 0 ? fs / Float(bestLag) : nil
    }

    /// Maps a buffer's RMS loudness from -50 dB ... -10 dB onto 0 ... 1.
    nonisolated private static func level(of buffer: AVAudioPCMBuffer) -> CGFloat {
        guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        let n = Int(buffer.frameLength)
        var sum: Float = 0
        for i in 0..<n { sum += data[i] * data[i] }
        let rms = sqrt(sum / Float(n))
        let db = 20 * log10(max(rms, 1e-7))
        return CGFloat(min(max((db + 50) / 40, 0), 1))
    }

    // MARK: File transcription (Watch recordings)

    /// Transcribes an audio file independently of live recording. Prefers the
    /// iOS 26 SpeechAnalyzer (its models install on demand); falls back to
    /// SFSpeechRecognizer.
    nonisolated static func transcribeFile(at url: URL) async -> String? {
        if let text = await analyzerTranscribe(url), !text.isEmpty { return text }
        return await legacyTranscribe(url)
    }

    /// The on-device language model for the person's locale, installed if needed.
    nonisolated static func readyTranscriber() async -> SpeechTranscriber? {
        guard SpeechTranscriber.isAvailable,
              let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale.current) else {
            print("[utter] SpeechTranscriber unavailable for \(Locale.current.identifier)")
            return nil
        }
        let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
        do {
            if let install = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                print("[utter] downloading speech model for \(locale.identifier)…")
                try await install.downloadAndInstall()
            }
            return transcriber
        } catch {
            print("[utter] speech model install failed: \(error)")
            return nil
        }
    }

    nonisolated private static func analyzerTranscribe(_ url: URL) async -> String? {
        guard let transcriber = await readyTranscriber() else { return nil }
        do {
            let file = try AVAudioFile(forReading: url)
            let analyzer = SpeechAnalyzer(modules: [transcriber])
            async let text: String = transcriber.results.reduce(into: "") { partial, result in
                if result.isFinal { partial += String(result.text.characters) }
            }
            try await analyzer.start(inputAudioFile: file, finishAfterFile: true)
            let result = try await text.trimmingCharacters(in: .whitespacesAndNewlines)
            print("[utter] analyzer transcript: \(result)")
            return result
        } catch {
            print("[utter] analyzer failed: \(error)")
            return nil
        }
    }

    nonisolated private static func legacyTranscribe(_ url: URL) async -> String? {
        guard await ensureSpeechAuthorized() else { return nil }
        guard let recognizer = makeRecognizer(), recognizer.isAvailable || !trustsAvailability else {
            print("[utter] recognizer unavailable")
            return nil
        }

        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false

        let once = Once()
        let text: String? = await withCheckedContinuation { cont in
            _ = recognizer.recognitionTask(with: request) { result, error in
                if let result, result.isFinal {
                    once.run { cont.resume(returning: result.bestTranscription.formattedString) }
                } else if let error {
                    print("[utter] legacy transcribe failed: \(error)")
                    once.run { cont.resume(returning: nil) }
                }
            }
        }
        withExtendedLifetime(recognizer) {}
        print("[utter] legacy transcript: \(text ?? "nil")")
        return text
    }
}

/// Runs a closure at most once, from any thread.
nonisolated private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var fired = false

    func run(_ body: () -> Void) {
        lock.lock()
        defer { lock.unlock() }
        guard !fired else { return }
        fired = true
        body()
    }
}

/// The voice level on its own: smoothed (quick to rise, slower to fall, like a
/// VU meter) so motion flows instead of stepping, and published separately so
/// only the small views that move with the voice redraw.
@MainActor
final class VoiceLevel: ObservableObject {
    /// Loudness envelope: up in ~50 ms when you start a word, settling over
    /// ~0.3 s after it, like the reference orb.
    @Published private(set) var value: CGFloat = 0
    /// Voice pitch, 0 (≈80 Hz) ... 1 (≈350 Hz). Held through gaps.
    @Published private(set) var pitch: CGFloat = 0.5

    func push(_ raw: CGFloat, hz: Float? = nil) {
        let k: CGFloat = raw > value ? 0.38 : 0.08
        let next = value + (raw - value) * k
        if abs(next - value) > 0.003 { value = next }
        if let hz, hz > 0 {
            let target = CGFloat(min(1, max(0, log2(hz / 80) / log2(350.0 / 80))))
            pitch += (target - pitch) * 0.25
        }
    }

    func reset() { value = 0; pitch = 0.5 }
}
