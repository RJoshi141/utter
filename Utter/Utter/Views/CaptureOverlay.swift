//
//  CaptureOverlay.swift
//  Utter
//
//  The signature moment: the orb swells with your voice over a soft gradient field.
//

import SwiftUI

struct CaptureOverlay: View {
    @ObservedObject var speech: SpeechManager
    let startedAt: Date

    var body: some View {
        ZStack {
            NightBackdrop(glow: 0)
            GradientWash(colors: washColors, speed: 1.6)
                .opacity(0.55)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 1.2), value: guess)

            VStack(spacing: 0) {
                HStack {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Theme.danger)
                            .frame(width: 7, height: 7)
                            .opacity(speech.isRecording ? 1 : 0)
                        Text(speech.isRecording ? "listening" : "got it.")
                            .contentTransition(.opacity)
                    }
                    Spacer()
                    TimelineView(.periodic(from: startedAt, by: 1)) { context in
                        Text(Self.clock(context.date.timeIntervalSince(startedAt)))
                            .monospacedDigit()
                    }
                }
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.fg)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .glassEffect(.regular, in: .capsule)
                .padding(.horizontal, 20)
                .padding(.top, 12)

                Spacer(minLength: 24)

                // What you've said so far, as a speech bubble.
                Group {
                    if speech.transcript.isEmpty {
                        Text("say it.")
                            .font(Theme.display(40))
                            .tracking(-0.8)
                            .foregroundStyle(Theme.fg.opacity(0.25))
                    } else {
                        Text(speech.transcript)
                            .font(.system(size: 22))
                            .foregroundStyle(Theme.fg)
                            .multilineTextAlignment(.leading)
                            .lineLimit(7)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 14)
                            .glassEffect(.regular.tint(washColors[min(2, washColors.count - 1)].opacity(0.18)),
                                         in: UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 6, bottomTrailingRadius: 24, topTrailingRadius: 24, style: .continuous))
                            .transition(.scale(scale: 0.9, anchor: .bottomLeading).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 28)
                .animation(Theme.snappy, value: speech.transcript)

                Spacer(minLength: 24)

                // Your voice, seen: the orb and its aura swell as you talk.
                // Only this redraws with the mic.
                LiveLevel(meter: speech.meter) { level, pitch in
                    ZStack {
                        Aura(colors: washColors, level: level, blur: 36)
                            .frame(width: 260, height: 260)
                        OrbButton(mode: speech.isRecording ? .recording : .saved, level: level, pitch: pitch, guess: guess, core: 0.28)
                            .frame(width: 190, height: 190)
                    }
                }
                .frame(width: 340, height: 280)

                VStack(spacing: 8) {
                    HStack(spacing: 7) {
                        if let guess {
                            KindOrb(kind: guess, size: 14)
                                .transition(.scale.combined(with: .opacity))
                        }
                        Text(guessLine)
                            .contentTransition(.opacity)
                    }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.fg)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .glassEffect(guess.map { .regular.tint($0.gradient[2].opacity(0.3)) } ?? .regular, in: .capsule)
                    .animation(Theme.snappy, value: guess)

                    Text(speech.isRecording ? "let go to save" : " ")
                        .font(Theme.caption)
                        .foregroundStyle(Theme.text2)
                }
                .padding(.top, 28)
                .padding(.bottom, 30)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(speech.transcript.isEmpty ? "Listening" : speech.transcript)
    }

    /// The backdrop leans toward the guessed kind.
    private var washColors: [Color] {
        guard let guess else { return Theme.brand }
        return guess.gradient + [Theme.brand[0]]
    }

    /// The live category guess from what's been said so far.
    private var guess: MemoCategory? {
        let text = speech.transcript.trimmed
        return text.isEmpty ? nil : Categorizer.category(for: text)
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
