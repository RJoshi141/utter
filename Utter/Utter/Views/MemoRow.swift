//
//  MemoRow.swift
//  Utter
//

import SwiftUI

/// One thought on the Today timeline: a checkable node on the time rail,
/// and the thought itself in a soft speech bubble tinted by its category.
struct MemoRow: View {
    let memo: VoiceMemo
    var onToggle: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            TimelineNode(category: memo.category, done: memo.isDone, size: 20, action: onToggle)
                .padding(.top, 12)
                .frame(width: 22)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(alignment: .top) {
                    // The rail runs through the gap between rows, so a day reads as one thread.
                    Rectangle()
                        .fill(Color(hex: "2A2A2A"))
                        .frame(width: 2)
                        .padding(.vertical, -6)
                }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Glyph(memo.category.glyphKind)
                        .fill(memo.category.tint)
                        .frame(width: 12, height: 12)
                    Text(memo.category.label)
                        .foregroundStyle(memo.category.tint)
                    Spacer(minLength: 8)
                    if memo.fromWatch {
                        Image(systemName: Icon.watch)
                            .accessibilityLabel("from Apple Watch")
                    }
                    Text(memo.date.formatted(date: .omitted, time: .shortened))
                }
                .font(Theme.rounded(12, .bold))
                .foregroundStyle(Theme.muted)

                Text(memo.text)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.paper.opacity(memo.isDone ? 0.4 : 1))
                    .strikethrough(memo.isDone, color: Theme.paper.opacity(0.4))
                    .lineLimit(5)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(
                SpeechBubble()
                    .fill(memo.category.tint.opacity(memo.isDone ? 0.06 : 0.17))
            )
            .opacity(memo.isDone ? 0.8 : 1)
        }
        .contentShape(Rectangle())
        .animation(Theme.snappy, value: memo.isDone)
    }
}

/// The rail's node: an open ring for a live thought, a filled tick once done.
struct TimelineNode: View {
    let category: MemoCategory
    let done: Bool
    var size: CGFloat = 20
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(done ? category.tint : Theme.ink)
                Circle().strokeBorder(category.tint, lineWidth: size * 0.13)
                if done {
                    Glyph(.check)
                        .fill(Theme.ink)
                        .frame(width: size * 0.55, height: size * 0.55)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: size, height: size)
            .contentShape(Circle().inset(by: -10))
        }
        .buttonStyle(PressableStyle(scale: 0.8))
        .accessibilityLabel(done ? "Mark not done" : "Mark done")
    }
}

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
