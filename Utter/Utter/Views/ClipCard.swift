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
                Circle().fill(Theme.paper)
                Image(systemName: "applewatch")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 4) {
                switch clip.status {
                case .transcribing:
                    Text("transcribing…")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.paper.opacity(0.6))
                        .phaseAnimator([0.35, 1]) { content, phase in
                            content.opacity(phase)
                        } animation: { _ in .easeInOut(duration: 0.8) }
                case .ready(let text):
                    Text(text)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.paper)
                        .lineLimit(2)
                case .failed:
                    Text("couldn't make that out")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.paper.opacity(0.6))
                }
                Text(clip.date.formatted(date: .omitted, time: .shortened))
                    .font(Theme.rounded(12, .semibold))
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            switch clip.status {
            case .transcribing:
                EmptyView()
            case .ready:
                Text("review")
                    .font(Theme.rounded(14, .heavy))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.paper))
            case .failed:
                HStack(spacing: 8) {
                    Button(action: onRetry) { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel("Retry")
                    Button(action: onToss) { Image(systemName: "xmark") }
                        .accessibilityLabel("Toss")
                }
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.paper)
                .buttonStyle(PressableStyle(scale: 0.8))
            }
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Theme.paper.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        }
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onTapGesture { if case .ready = clip.status { onReview() } }
    }
}
