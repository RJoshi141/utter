//
//  CaptureOverlay.swift
//  Utter
//
//  The signature moment: the screen inverts to paper while you talk.
//

import SwiftUI

struct CaptureOverlay: View {
    @ObservedObject var speech: SpeechManager
    let startedAt: Date

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Theme.ink)
                            .frame(width: 8, height: 8)
                            .opacity(speech.isRecording ? 1 : 0.25)
                        Text(speech.isRecording ? "listening" : "got it.")
                            .font(Theme.rounded(15, .heavy))
                            .contentTransition(.opacity)
                    }
                    Spacer()
                    TimelineView(.periodic(from: startedAt, by: 1)) { context in
                        Text(Self.clock(context.date.timeIntervalSince(startedAt)))
                            .font(Theme.rounded(15, .bold))
                            .monospacedDigit()
                    }
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 28)
                .padding(.top, 12)

                Spacer(minLength: 24)

                Text(speech.transcript.isEmpty ? "say it." : speech.transcript)
                    .font(Theme.display(speech.transcript.isEmpty ? 44 : 30))
                    .tracking(-0.6)
                    .foregroundStyle(Theme.ink.opacity(speech.transcript.isEmpty ? 0.18 : 1))
                    .multilineTextAlignment(.center)
                    .lineLimit(6)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 28)
                    .animation(Theme.snappy, value: speech.transcript)

                Spacer(minLength: 24)

                ThinkingBlob(
                    level: speech.levels.recentLevel,
                    guess: guess,
                    colorAmount: colorAmount
                )
                .frame(width: 210, height: 210)

                VStack(spacing: 6) {
                    HStack(spacing: 7) {
                        if let guess {
                            Glyph(guess.glyphKind)
                                .fill(Theme.ink)
                                .frame(width: 15, height: 15)
                                .transition(.scale.combined(with: .opacity))
                        }
                        Text(guessLine)
                            .contentTransition(.opacity)
                    }
                    .font(Theme.rounded(16, .heavy))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(guess?.tint ?? Theme.ink.opacity(0.06)))
                    .animation(Theme.snappy, value: guess)

                    Text(speech.isRecording ? "let go to save" : " ")
                        .font(Theme.rounded(13, .semibold))
                        .foregroundStyle(Theme.ink.opacity(0.4))
                }
                .padding(.top, 24)
                .padding(.bottom, 30)
            }
        }
        .preferredColorScheme(.light)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(speech.transcript.isEmpty ? "Listening" : speech.transcript)
    }

    /// The live category guess from what's been said so far.
    private var guess: MemoCategory? {
        let text = speech.transcript.trimmed
        return text.isEmpty ? nil : Categorizer.category(for: text)
    }

    /// Color seeps in with the voice, and stays once there are words.
    private var colorAmount: Double {
        speech.transcript.isEmpty ? min(1, Double(speech.levels.recentLevel) * 1.6) : 1
    }

    private var guessLine: String {
        guard let guess else { return speech.isRecording ? "thinking…" : "got it." }
        return "sounds like \(guess == .idea ? "an" : "a") \(guess.label)"
    }

    static func clock(_ interval: TimeInterval) -> String {
        let s = max(0, Int(interval))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
