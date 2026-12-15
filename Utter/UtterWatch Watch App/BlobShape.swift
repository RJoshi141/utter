//
//  BlobShape.swift
//  Utter
//
//  The utter. mark: a soft speech blob that idles gently and wobbles with your voice.
//  Mirrored from the iPhone target (Utter/DesignSystem/BlobShape.swift) — keep in sync.
//

import SwiftUI

struct BlobShape: Shape {
    /// Time-driven phase, in radians.
    var phase: Double
    /// How far the outline deviates from a circle, as a fraction of the radius.
    var amplitude: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(phase, amplitude) }
        set { phase = newValue.first; amplitude = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let amp = max(0, amplitude)
        // Shrink the base radius so the wobbliest outline still fits in rect.
        let radius = min(rect.width, rect.height) / 2 / (1 + amp)
        let steps = 120
        var path = Path()
        for i in 0..<steps {
            let t = Double(i) / Double(steps) * 2 * .pi
            let wobble = 0.5 * sin(3 * t + phase)
                + 0.3 * sin(5 * t - phase * 1.3)
                + 0.2 * sin(2 * t + phase * 0.7)
            let r = radius * (1 + amp * wobble)
            let point = CGPoint(x: center.x + r * cos(t), y: center.y + r * sin(t))
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// A living blob. `level` is 0...1 (voice loudness); `calm` is the idle wobble.
struct BlobView: View {
    var level: CGFloat = 0
    var calm: Double = 0.045
    var speed: Double = 0.9
    var color: Color = Theme.paper

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let epoch = Date()

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSince(Self.epoch)
            BlobShape(
                phase: reduceMotion ? 0.6 : t * speed,
                amplitude: reduceMotion ? 0.03 : calm + Double(level) * 0.14
            )
            .fill(color)
        }
        .animation(.spring(response: 0.22, dampingFraction: 0.55)) { content in
            content.scaleEffect(1 + level * 0.1)
        }
    }
}

extension Array where Element == CGFloat {
    /// Smoothed recent loudness (0...1) from a rolling buffer of levels.
    var recentLevel: CGFloat {
        let tail = suffix(3)
        guard !tail.isEmpty else { return 0 }
        return tail.reduce(0, +) / CGFloat(tail.count)
    }
}

/// The recording blob "thinking": pastels drift in like a lava lamp as you talk,
/// and lean toward the category it guesses. `guess == nil` mixes all four.
struct ThinkingBlob: View {
    var level: CGFloat = 0
    var guess: MemoCategory? = nil
    /// 0 = plain base color, 1 = full color.
    var colorAmount: Double = 1
    var base: Color = Theme.ink

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let epoch = Date()

    /// 3×3 mesh colors. The centre is the strongest voice in the mix.
    private var colors: [Color] {
        let m = MemoCategory.todo.tint, p = MemoCategory.reminder.tint
        let l = MemoCategory.idea.tint, s = MemoCategory.note.tint
        guard let guess else { return [m, p, l, s, l, m, p, s, m] }
        let g = guess.tint
        let o = MemoCategory.allCases.filter { $0 != guess }.map(\.tint)
        return [g, o[0], g, g, g, g, o[1], g, o[2]]
    }

    /// Mesh points; the inner ones wander so the colors swirl.
    private func points(_ t: Double) -> [SIMD2<Float>] {
        func w(_ base: Float, _ speed: Double, _ offset: Double, _ amount: Float = 0.16) -> Float {
            base + Float(sin(t * speed + offset)) * amount
        }
        return [
            [0, 0], [w(0.5, 0.9, 0), 0], [1, 0],
            [0, w(0.5, 1.1, 1)], [w(0.5, 1.3, 2, 0.22), w(0.5, 1.0, 3, 0.22)], [1, w(0.5, 0.8, 4)],
            [0, 1], [w(0.5, 1.2, 5), 1], [1, 1],
        ]
    }

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSince(Self.epoch) * (guess == nil ? 1.4 : 0.9)
            let shape = BlobShape(
                phase: reduceMotion ? 0.6 : context.date.timeIntervalSince(Self.epoch) * 0.9,
                amplitude: reduceMotion ? 0.03 : 0.06 + Double(level) * 0.14
            )
            ZStack {
                shape.fill(base)
                MeshGradient(width: 3, height: 3, points: points(t), colors: colors, smoothsColors: true)
                    .clipShape(shape)
                    .opacity(colorAmount)
            }
        }
        .animation(.easeInOut(duration: 0.9), value: guess)
        .animation(.easeInOut(duration: 0.6), value: colorAmount)
        .animation(.spring(response: 0.22, dampingFraction: 0.55)) { content in
            content.scaleEffect(1 + level * 0.1)
        }
    }
}
