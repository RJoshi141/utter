//
//  ClipCard.swift
//  Utter
//

import SwiftUI

/// A Watch recording waiting on the phone.
struct ClipCard: View {
    let clip: MemoStore.Clip
    var onReview: () -> Void
    var onRetry: () -> Void
    var onToss: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Orb(grain: false, shadow: false)
                Image(systemName: "applewatch")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 4) {
                switch clip.status {
                case .transcribing:
                    Text("transcribing…")
                        .font(Theme.body)
                        .foregroundStyle(Theme.fg.opacity(0.6))
                        .phaseAnimator([0.35, 1]) { content, phase in
                            content.opacity(phase)
                        } animation: { _ in .easeInOut(duration: 0.8) }
                case .ready(let text):
                    Text(text)
                        .font(Theme.body)
                        .foregroundStyle(Theme.fg)
                        .lineLimit(2)
                case .failed:
                    Text("couldn't make that out")
                        .font(Theme.body)
                        .foregroundStyle(Theme.fg.opacity(0.6))
                }
                Text(clip.date.formatted(date: .omitted, time: .shortened))
                    .font(Theme.rounded(12, .medium))
                    .foregroundStyle(Theme.text2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            switch clip.status {
            case .transcribing:
                EmptyView()
            case .ready:
                Text("review")
                    .font(Theme.rounded(14, .medium))
                    .foregroundStyle(Theme.isLight ? Color.white : Theme.fg)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .glass(.primary, in: Capsule())
            case .failed:
                HStack(spacing: 8) {
                    Button(action: onRetry) { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel("Retry")
                    Button(action: onToss) { Image(systemName: "xmark") }
                        .accessibilityLabel("Toss")
                }
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.fg)
                .buttonStyle(PressableStyle(scale: 0.8))
            }
        }
        .padding(16)
        .card()
        .contentShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .onTapGesture { if case .ready = clip.status { onReview() } }
    }
}
