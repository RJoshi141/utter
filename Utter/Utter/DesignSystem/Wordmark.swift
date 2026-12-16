//
//  Wordmark.swift
//  Utter
//
//  Mirrored in the Watch target — keep in sync.
//

import SwiftUI

/// Lowercase "utter" with a breathing period that drifts through the category pastels.
struct Wordmark: View {
    var size: CGFloat = 30
    var color: Color = Theme.paper
    var breathing = true

    @State private var breathe = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: size * 0.04) {
            Text("utter")
                .font(Theme.display(size))
                .tracking(-size * 0.035)
                .foregroundStyle(color)
            Group {
                if breathing && !reduceMotion {
                    Circle()
                        .phaseAnimator(MemoCategory.allCases) { dot, category in
                            dot.foregroundStyle(category.tint)
                        } animation: { _ in .easeInOut(duration: 1.6) }
                } else {
                    Circle().foregroundStyle(MemoCategory.todo.tint)
                }
            }
            .frame(width: size * 0.2, height: size * 0.2)
            .scaleEffect(breathe ? 1.12 : 0.88)
            .alignmentGuide(.lastTextBaseline) { d in d[.bottom] - size * 0.02 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("utter")
        .onAppear {
            guard breathing, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                breathe = true
            }
        }
    }
}

/// The app mark: a living blob.
struct UtterMark: View {
    var level: CGFloat = 0
    var calm: Double = 0.045
    var blob: Color = Theme.paper

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            BlobView(level: level, calm: calm, color: blob)
                .frame(width: side, height: side)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
