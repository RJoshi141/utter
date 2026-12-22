//
//  ContentView.swift
//  UtterWatch Watch App
//
//  Created by Ritika Joshi on 3/14/26.
//

import SwiftUI
import WatchKit

enum CaptureState {
    case capture   // idle or recording: one view so the hold gesture survives
    case review
    case sending
}

struct ContentView: View {
    @EnvironmentObject private var connectivity: WatchConnectivityManager
    @StateObject private var recorder = WatchAudioRecorder()
    @AppStorage("hasOnboarded") private var hasOnboarded = false
    @State private var state: CaptureState = .capture
    @State private var confirmToss = false

    @State private var page = 0
    @State private var path: [UUID] = []

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()

            if !hasOnboarded {
                IntroView { withAnimation(.smooth) { hasOnboarded = true } }
                    .transition(.opacity)
            } else {
                NavigationStack(path: $path) {
                    // Swipe or turn the crown: blob → today → your week.
                    TabView(selection: $page) {
                        captureFlow
                            .tag(0)
                        TodayScreen()
                            .containerBackground(for: .tabView) { MistBackdrop() }
                            .tag(1)
                        StatsScreen()
                            .containerBackground(for: .tabView) { MistBackdrop() }
                            .tag(2)
                    }
                    .tabViewStyle(.verticalPage)
                    #if DEBUG
                    .onAppear {
                        // Simulator screenshots: launch with `-startPage 1` (today) or `2` (week).
                        let args = ProcessInfo.processInfo.arguments
                        if let i = args.firstIndex(of: "-startPage"), i + 1 < args.count, let n = Int(args[i + 1]) {
                            page = n
                        }
                        if args.contains("-previewDetail"), let first = connectivity.memos.first(where: { $0.category == .reminder }) ?? connectivity.memos.first {
                            page = 1
                            path = [first.id]
                        }
                    }
                    #endif
                    .navigationDestination(for: UUID.self) { id in
                        MemoDetailScreen(id: id)
                            .containerBackground(for: .navigation) { MistBackdrop() }
                    }
                }
                .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private var captureFlow: some View {
        ZStack {
            switch state {
            case .capture:
                CaptureScreen(recorder: recorder) { go(.review) }
                    .transition(.opacity)
            case .review:
                ReviewScreen(
                    recorder: recorder,
                    onToss: { confirmToss = true },
                    onSend: {
                        recorder.stopPlayback()
                        if let url = recorder.lastRecordingURL { connectivity.sendAudioFile(url) }
                        go(.sending)
                    }
                )
                .transition(.asymmetric(insertion: .scale(scale: 0.9).combined(with: .opacity), removal: .opacity))
            case .sending:
                SendingScreen(state: connectivity.transferState, memos: connectivity.memos) {
                    connectivity.reset()
                    go(.capture)
                } retry: {
                    connectivity.retry()
                }
                .transition(.opacity)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("-previewReview") {
                recorder.loadPreview()
                state = .review
            }
        }
        #endif
        .sheet(isPresented: $confirmToss) {
            WatchConfirmDelete(
                title: "toss this recording?",
                text: "\(Int(recorder.lastDuration.rounded()))s of you thinking out loud",
                confirmTitle: "toss"
            ) {
                recorder.deleteLastRecording()
                go(.capture)
            }
        }
    }

    private func go(_ next: CaptureState) {
        withAnimation(Theme.snappy) { state = next }
    }
}

// MARK: - Intro

private struct IntroView: View {
    var onStart: () -> Void

    /// Thoughts drifting up, as on the iPhone's first onboarding page.
    private let said = ["call mom at 6", "book flights", "idea: voice-first notes", "dentist thursday 3pm"]

    var body: some View {
        ZStack {
            // The iPhone's first onboarding page, made for the wrist.
            ColorField(style: .first)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    drifting
                        .frame(height: 62)

                    Text("say it.\nwe'll sort it.")
                        .font(Theme.poster(26))
                        .tracking(-1)
                        .lineSpacing(-4)
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("voice notes for your wrist and your phone. just say it, no tidying.")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)

                    Button(action: onStart) {
                        HStack(spacing: 6) {
                            Text("start talking")
                            Image(systemName: "mic.fill")
                        }
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(Color(hex: "16161A")))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                }
                .padding(.horizontal, 6)
            }
        }
    }

    /// Outlined thought pills rising and fading, like the iPhone page.
    private var drifting: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                ForEach(Array(said.enumerated()), id: \.offset) { i, text in
                    let phase = (t / 9 + Double(i) / Double(said.count)).truncatingRemainder(dividingBy: 1)
                    Text(text)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(.white.opacity(0.1)))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.4), lineWidth: 0.6))
                        .fixedSize()
                        .position(x: geo.size.width * [0.32, 0.68, 0.45, 0.6][i],
                                  y: geo.size.height * (1.1 - phase * 1.2))
                        .opacity(sin(phase * .pi))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Capture (idle + recording)

private struct CaptureScreen: View {
    @ObservedObject var recorder: WatchAudioRecorder
    var onRecorded: () -> Void

    @State private var pressStart: Date?
    @State private var startedAt = Date()
    @State private var hint: String?
    /// Once the voice is heard, the color stays in the blob for this recording.
    @State private var heardVoice = false

    private var recording: Bool { recorder.isRecording }

    var body: some View {
        ZStack {

            VStack(spacing: 8) {
                ZStack {
                    if recording {
                        TimelineView(.periodic(from: startedAt, by: 1)) { context in
                            Text(clock(context.date.timeIntervalSince(startedAt)))
                                .font(Theme.rounded(17, .medium))
                                .monospacedDigit()
                                .foregroundStyle(Theme.fg)
                        }
                        .transition(.opacity)
                    } else {
                        Wordmark(size: 17)
                            .transition(.opacity)
                    }
                }
                .frame(height: 22)

                ZStack {
                    OrbButton(mode: recording ? .recording : .idle, level: recording ? recorder.levels.recentLevel : 0, core: 0.28,
                              shadow: false)
                        .frame(width: 130, height: 130)
                }
                .frame(width: 130, height: 130)
                .onChange(of: recorder.levels.recentLevel) { _, level in
                    if recording && level > 0.35 { heardVoice = true }
                }
                .scaleEffect(pressStart != nil && !recording ? 0.92 : 1)

                Text(hint ?? (recording ? (heardVoice ? "thinking…" : "let go to save") : "hold to talk"))
                    .font(Theme.rounded(13, .medium))
                    .foregroundStyle(Theme.text2)
                    .contentTransition(.opacity)
            }
            .animation(Theme.snappy, value: recording)
            .animation(Theme.snappy, value: hint)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .contentShape(Rectangle())
        // A long press (not a drag) so vertical paging and the crown still work.
        .onLongPressGesture(minimumDuration: 0.2, maximumDistance: 40) {
            start()
        } onPressingChanged: { pressing in
            pressStart = pressing ? .now : nil
            if !pressing { finish() }
        }
        .accessibilityElement()
        .accessibilityLabel(recording ? "Recording" : "Record")
        .accessibilityHint("Hold to talk, let go to save.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            if recording { finish() } else { start() }
        }
    }

    private func start() {
        do {
            try recorder.startRecording()
            heardVoice = false
            startedAt = .now
            hint = nil
            WatchSounds.play(.listen)
        } catch {
            flash("mic's busy")
        }
    }

    private func finish() {
        guard recorder.isRecording else { return }
        let held = Date.now.timeIntervalSince(startedAt) >= 0.4
        recorder.stopRecording()
        if held {
            WatchSounds.play(.release)
            onRecorded()
        } else {
            recorder.deleteLastRecording()
            flash("keep holding")
        }
    }

    private func flash(_ message: String) {
        hint = message
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if hint == message { hint = nil }
        }
    }

    private func clock(_ t: TimeInterval) -> String {
        let s = max(0, Int(t))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Review

private struct ReviewScreen: View {
    @ObservedObject var recorder: WatchAudioRecorder
    var onToss: () -> Void
    var onSend: () -> Void

    var body: some View {
        ZStack {
            // The voice you just left, still glowing.
            Aura(level: recorder.isPlaying ? 0.4 : 0, blur: 30)
                .frame(width: 150, height: 150)
                .offset(y: -40)
                .opacity(0.55)

            VStack(spacing: 8) {
                Text("keep it?")
                    .font(Theme.poster(24))
                    .tracking(-0.8)
                    .foregroundStyle(Theme.fg)

                // Your words as a voiceprint: tap to listen; it lights up as it plays.
                Button { recorder.togglePlayback() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: recorder.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.fg)
                            .contentTransition(.symbolEffect(.replace))
                        VoiceprintBars(levels: recorder.history, progress: recorder.playbackProgress, bars: 22)
                            .frame(height: 26)
                        Text(duration)
                            .font(Theme.rounded(12, .medium))
                            .monospacedDigit()
                            .foregroundStyle(Theme.text2)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .glass(in: Capsule())
                }
                .buttonStyle(WatchPressStyle())
                .accessibilityLabel(recorder.isPlaying ? "Pause" : "Play back")

                HStack(spacing: 14) {
                    Button(action: onToss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.danger)
                            .frame(width: 50, height: 50)
                            .glass(in: Circle())
                    }
                    .accessibilityLabel("Toss")

                    Button(action: onSend) {
                        ZStack {
                            Orb(grain: false, shadow: false)
                                .frame(width: 56, height: 56)
                            Image(systemName: "arrow.up")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.white)
                        }
                        .frame(width: 56, height: 56)
                    }
                    .accessibilityLabel("Send to iPhone")
                }
                .buttonStyle(WatchPressStyle())
                .padding(.top, 4)
            }
            .padding(.horizontal, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var duration: String {
        let s = max(1, Int(recorder.lastDuration.rounded()))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

private struct WatchPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Sending / sent / queued

private struct SendingScreen: View {
    let state: WatchConnectivityManager.TransferState
    /// The phone's memo list, synced back. A new watch memo appearing here
    /// means the phone has transcribed and sorted what was just sent.
    let memos: [VoiceMemo]
    var done: () -> Void
    var retry: () -> Void

    @State private var knownIDs: Set<UUID>? = nil
    @State private var sorted: VoiceMemo? = nil

    private var newlySorted: VoiceMemo? {
        guard let knownIDs else { return nil }
        return memos.first { $0.fromWatch && !knownIDs.contains($0.id) }
    }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                switch state {
                case .idle, .sending:
                    ZStack {
                        Orb(speed: state == .sending ? 2.5 : 1)
                            .frame(width: 64, height: 64)
                    }
                    .frame(width: 70, height: 70)
                    .transition(.scale.combined(with: .opacity))
                case .sent where sorted != nil:
                    let memo = sorted!
                    KindOrb(kind: memo.category, size: 70, live: true, symbol: true)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                case .sent, .queued:
                    ZStack {
                        Orb()
                        Image(systemName: state == .sent ? "checkmark" : "clock")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 70, height: 70)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                case .failed:
                    ZStack {
                        Circle().fill(Theme.sunken)
                        Image(systemName: "exclamationmark")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(Theme.fg)
                    }
                    .frame(width: 70, height: 70)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .frame(height: 76)

            Text(title)
                .font(Theme.display(20))
                .foregroundStyle(Theme.fg)
                .contentTransition(.opacity)
            Text(subtitle)
                .font(Theme.rounded(12, .medium))
                .foregroundStyle(Theme.text2)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            if state == .failed {
                Button("try again", action: retry)
                    .font(Theme.rounded(14, .medium))
                    .foregroundStyle(Theme.fg)
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .glass(.primary, in: Capsule())
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { if state != .sending { done() } }
        .animation(Theme.bouncy, value: state)
        .animation(Theme.bouncy, value: sorted)
        .onAppear { if knownIDs == nil { knownIDs = Set(memos.map(\.id)) } }
        .onChange(of: memos) {
            guard sorted == nil, let memo = newlySorted else { return }
            sorted = memo
            WatchSounds.play(.done)
        }
        .task(id: state) {
            switch state {
            case .sent:
                WatchSounds.play(.sent)
                // Give the phone a moment to transcribe and sort it, then
                // show where it landed. Leave quietly if it takes too long.
                for _ in 0..<12 where sorted == nil {
                    try? await Task.sleep(for: .milliseconds(500))
                }
                try? await Task.sleep(for: .seconds(sorted == nil ? 0.3 : 2.2))
                done()
            case .queued:
                WatchSounds.play(.queued)
                try? await Task.sleep(for: .seconds(2.5))
                done()
            case .failed:
                WatchSounds.play(.oops)
            default:
                break
            }
        }
    }

    private var title: String {
        switch state {
        case .idle, .sending: "sending…"
        case .sent: sorted.map { "\($0.category.label)." } ?? "sent."
        case .queued: "queued."
        case .failed: "hmm."
        }
    }

    private var subtitle: String {
        switch state {
        case .idle, .sending: "on its way to your phone"
        case .sent: sorted.map { "\u{201C}\($0.text)\u{201D}" } ?? "your phone will sort it"
        case .queued: "it'll send when your phone's near"
        case .failed: "couldn't reach your phone"
        }
    }
}
