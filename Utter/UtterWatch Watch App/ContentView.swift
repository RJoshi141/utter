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

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()

            if !hasOnboarded {
                IntroView { withAnimation(.smooth) { hasOnboarded = true } }
                    .transition(.opacity)
            } else {
                NavigationStack {
                    // Swipe or turn the crown: blob → today → your week.
                    TabView(selection: $page) {
                        captureFlow
                            .tag(0)
                        TodayScreen()
                            .tag(1)
                        StatsScreen()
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
                    }
                    #endif
                    .navigationDestination(for: UUID.self) { id in
                        MemoDetailScreen(id: id)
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Wordmark(size: 24)
                Text("say it.\nwe'll sort it.")
                    .font(Theme.display(19))
                    .tracking(-0.4)
                    .foregroundStyle(Theme.paper)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 6) {
                    step("1", "hold the blob")
                    step("2", "say what's on your mind")
                    step("3", "let go. your phone files it")
                }
                .padding(.top, 2)

                Button(action: onStart) {
                    Text("start")
                        .font(Theme.rounded(15, .heavy))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Theme.paper))
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .padding(.horizontal, 6)
        }
    }

    private func step(_ n: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(n)
                .font(Theme.rounded(12, .heavy))
                .foregroundStyle(Theme.ink)
                .frame(width: 18, height: 18)
                .background(Circle().fill(Theme.paper))
            Text(text)
                .font(Theme.rounded(13, .semibold))
                .foregroundStyle(Theme.paper.opacity(0.8))
        }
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
            // The signature inversion: paper floods out from the blob.
            Circle()
                .fill(Theme.paper)
                .frame(width: 90, height: 90)
                .scaleEffect(recording ? 4.5 : 0.01)
                .opacity(recording ? 1 : 0)
                .animation(.spring(response: 0.42, dampingFraction: 0.86), value: recording)

            VStack(spacing: 8) {
                ZStack {
                    if recording {
                        TimelineView(.periodic(from: startedAt, by: 1)) { context in
                            Text(clock(context.date.timeIntervalSince(startedAt)))
                                .font(Theme.rounded(17, .heavy))
                                .monospacedDigit()
                                .foregroundStyle(Theme.ink)
                        }
                        .transition(.opacity)
                    } else {
                        Wordmark(size: 17)
                            .transition(.opacity)
                    }
                }
                .frame(height: 22)

                ZStack {
                    if recording {
                        // Thinking: pastels swirl in as you speak.
                        ThinkingBlob(
                            level: recorder.levels.recentLevel,
                            colorAmount: heardVoice ? 1 : min(1, Double(recorder.levels.recentLevel) * 1.6)
                        )
                        .transition(.opacity)
                    } else {
                        UtterMark(blob: Theme.paper)
                            .transition(.opacity)
                    }
                }
                .frame(width: 96, height: 96)
                .onChange(of: recorder.levels.recentLevel) { _, level in
                    if recording && level > 0.35 { heardVoice = true }
                }
                .scaleEffect(pressStart != nil && !recording ? 0.92 : 1)

                Text(hint ?? (recording ? (heardVoice ? "thinking…" : "let go to save") : "hold to talk"))
                    .font(Theme.rounded(13, .bold))
                    .foregroundStyle(recording ? Theme.ink.opacity(0.5) : Theme.muted)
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
        VStack(spacing: 6) {
            Text("keep it?")
                .font(Theme.display(22))
                .tracking(-0.5)
                .foregroundStyle(Theme.paper)
            Text(duration)
                .font(Theme.rounded(13, .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.muted)

            HStack(spacing: 10) {
                Button(action: onToss) {
                    roundIcon("xmark", fill: Theme.surface, ink: Theme.paper)
                }
                .accessibilityLabel("Toss")

                Button { recorder.togglePlayback() } label: {
                    ZStack {
                        roundIcon(recorder.isPlaying ? "pause.fill" : "play.fill", fill: Theme.surface, ink: Theme.paper)
                        Circle()
                            .trim(from: 0, to: recorder.playbackProgress)
                            .stroke(Theme.paper, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .frame(width: 48, height: 48)
                    }
                }
                .accessibilityLabel(recorder.isPlaying ? "Pause" : "Play")

                Button(action: onSend) {
                    roundIcon("arrow.up", fill: Theme.paper, ink: Theme.ink)
                }
                .accessibilityLabel("Send to iPhone")
            }
            .buttonStyle(WatchPressStyle())
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var duration: String {
        let s = max(1, Int(recorder.lastDuration.rounded()))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func roundIcon(_ name: String, fill: Color, ink: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: 17, weight: .heavy))
            .foregroundStyle(ink)
            .frame(width: 48, height: 48)
            .background(Circle().fill(fill))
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
                    UtterMark(calm: 0.12)
                        .frame(width: 70, height: 70)
                        .transition(.scale.combined(with: .opacity))
                case .sent where sorted != nil:
                    let memo = sorted!
                    ZStack {
                        BlobView(calm: 0.03, color: memo.category.tint)
                        Glyph(memo.category.glyphKind)
                            .fill(Theme.ink)
                            .frame(width: 30, height: 30)
                    }
                    .frame(width: 70, height: 70)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                case .sent, .queued:
                    ZStack {
                        BlobView(calm: 0.03, color: Theme.paper)
                        Image(systemName: state == .sent ? "checkmark" : "clock")
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundStyle(Theme.ink)
                    }
                    .frame(width: 70, height: 70)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                case .failed:
                    ZStack {
                        BlobView(calm: 0.03, color: Theme.surface)
                        Image(systemName: "exclamationmark")
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundStyle(Theme.paper)
                    }
                    .frame(width: 70, height: 70)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .frame(height: 76)

            Text(title)
                .font(Theme.display(20))
                .foregroundStyle(Theme.paper)
                .contentTransition(.opacity)
            Text(subtitle)
                .font(Theme.rounded(12, .semibold))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            if state == .failed {
                Button("try again", action: retry)
                    .font(Theme.rounded(14, .heavy))
                    .foregroundStyle(Theme.ink)
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Theme.paper))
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
