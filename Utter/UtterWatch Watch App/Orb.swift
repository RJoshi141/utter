//
//  Orb.swift
//  Utter
//
//  The utter. mark: a soft, grainy orb of liquid colour that drifts at rest
//  and is stirred by your voice (see LiquidField). A white button sits in its middle.
//  Identical in both targets (UtterWatch Watch App/Orb.swift) — keep in sync.
//

import SwiftUI

extension Array where Element == CGFloat {
    /// Smoothed recent loudness (0...1) from a rolling buffer of levels.
    var recentLevel: CGFloat {
        let tail = suffix(3)
        guard !tail.isEmpty else { return 0 }
        return tail.reduce(0, +) / CGFloat(tail.count)
    }
}

/// Film grain, tiled. Laid over gradients so they read as soft light, not CSS.
struct Grain: View {
    var opacity: Double = 0.08

    var body: some View {
        Image("Grain")
            .resizable(resizingMode: .tile)
            .blendMode(.overlay)
            .opacity(opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A 3×3 mesh whose inner points wander, so the colours swirl.
struct DriftingMesh: View {
    var colors: [Color]
    /// Multiplies the drift; 0 freezes it.
    var speed: Double = 1
    /// How far the inner points wander, as a fraction of the size.
    var reach: Float = 0.2
    /// Voice energy, 0...1. A second current fades in on top of the slow
    /// drift while you talk. It runs on `voicePhase`, a clock that only moves
    /// while there's sound, so it follows your words and holds in the gaps.
    var energy: CGFloat = 0
    var voicePhase: Double = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let epoch = Date()

    /// Nine colours from any palette: cycled so neighbours differ.
    private var nine: [Color] {
        guard !colors.isEmpty else { return Array(repeating: .gray, count: 9) }
        let order = [0, 1, 2, 3, 1, 0, 2, 3, 1]
        return order.map { colors[$0 % colors.count] }
    }

    /// The mesh at drift time `t`, for drawing it more than once per frame.
    func mesh(at t: Double) -> MeshGradient {
        MeshGradient(width: 3, height: 3, points: points(t), colors: nine, smoothsColors: true)
    }

    /// Drift time for a date: the same clock the live view uses.
    func driftTime(_ date: Date) -> Double {
        date.timeIntervalSince(Self.epoch) * 0.8 * speed
    }

    private func points(_ t: Double) -> [SIMD2<Float>] {
        let v = voicePhase, voice = Float(min(1, energy)) * 1.4
        func w(_ base: Float, _ rate: Double, _ offset: Double, _ amount: Float) -> Float {
            base + Float(sin(t * rate + offset)) * amount
                 + Float(sin(v * rate * 1.3 + offset * 2.1)) * amount * voice
        }
        let r = reach, e = reach * 0.5
        return [
            [0, 0], [w(0.5, 0.7, 0, e), 0], [1, 0],
            [0, w(0.5, 0.9, 1, e)], [w(0.5, 0.8, 2, r), w(0.5, 0.6, 3, r)], [1, w(0.5, 0.75, 4, e)],
            [0, 1], [w(0.5, 0.85, 5, e), 1], [1, 1],
        ]
    }

    var body: some View {
        let frozen = reduceMotion || speed == 0
        TimelineView(.animation(paused: frozen)) { context in
            let t = frozen ? 1.3 : context.date.timeIntervalSince(Self.epoch) * 0.8 * speed
            MeshGradient(width: 3, height: 3, points: points(t), colors: nine, smoothsColors: true)
        }
    }
}

/// Light on a sphere: a soft highlight at the top-left, the far side falling
/// into shade, and a faint rim of bounced light. Laid over any round fill.
struct SphereShading: View {
    var strength: Double = 1

    var body: some View {
        ZStack {
            EllipticalGradient(
                colors: [.white.opacity(0.55), .white.opacity(0)],
                center: UnitPoint(x: 0.32, y: 0.26),
                startRadiusFraction: 0, endRadiusFraction: 0.42
            )
            .blendMode(.screen)
            EllipticalGradient(
                colors: [.clear, .clear, .black.opacity(0.14)],
                center: UnitPoint(x: 0.34, y: 0.28),
                startRadiusFraction: 0, endRadiusFraction: 0.95
            )
            Circle()
                .strokeBorder(
                    LinearGradient(colors: [.clear, .white.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1.5
                )
                .blur(radius: 1)
        }
        .opacity(strength)
        .allowsHitTesting(false)
    }
}

/// The orb as a body of water with colour in it.
///
/// - Colour: a fine mesh whose points are carried along an incompressible flow
///   (the curl of a stream function), so colour stretches, folds and smears,
///   keeping its history. It never stops: a constant idle current, stirred
///   harder by your voice (pitch makes the eddies finer and quicker).
/// - Surface: your voice disturbs it. Each syllable drops a disturbance at a
///   spot a little away from the centre; its front spreads out wobbly and
///   uneven (never a perfect circle) and fades, overlapping the others, over a
///   fast, always-moving chop.
/// - Light: the colour is refracted by the surface's slope, and crests facing
///   the light catch a soft, faint white.
final class LiquidField {
    #if os(watchOS)
    static let n = 10
    private static let k: Double = 20      // wave number of the fronts
    #else
    static let n = 14
    private static let k: Double = 28
    #endif

    private struct Drop {
        var origin: SIMD2<Double>
        var born: Double
        var strength: Double
        var wobble: (Double, Double, Double)
    }

    private var points: [SIMD2<Double>] = LiquidField.grid
    private var last: TimeInterval?
    private var time: Double = 0
    /// Flow clock: always moving, faster with voice.
    private var phase: Double = 0
    /// Loudness, eased: in over ~0.08 s, out over ~0.35 s.
    private(set) var energy: Double = 0
    private var drops: [Drop] = []
    private var spawn: Double = 0
    private var palette: [Color] = []

    private static let grid: [SIMD2<Double>] = (0..<n).flatMap { j in
        (0..<n).map { i in SIMD2(Double(i) / Double(n - 1), Double(j) / Double(n - 1)) }
    }

    private static func isEdge(_ k: Int) -> Bool {
        let i = k % n, j = k / n
        return i == 0 || j == 0 || i == n - 1 || j == n - 1
    }

    /// Where a point rests: its grid spot plus a slow wander.
    private static func home(_ k: Int, _ t: Double) -> SIMD2<Double> {
        let g = grid[k]
        guard !isEdge(k) else { return g }
        // Broad and quick: big soft blobs that keep morphing. Low spatial
        // frequency so neighbouring points never cross (no folds).
        return g + SIMD2(0.12 * sin(t * 2.4 + g.x * 5.1 + g.y * 2.3)
                           + 0.04 * sin(t * 3.7 - g.y * 4.2 + 1.3),
                         0.12 * cos(t * 2.1 + g.y * 4.7 + g.x * 1.9)
                           + 0.04 * cos(t * 3.3 + g.x * 4.4 + 0.7))
    }

    // MARK: Flow

    private func psi(_ x: Double, _ y: Double, fine a: Double) -> Double {
        let f = phase
        let w = sin(.pi * x) * sin(.pi * y)
        return w * (1.0 * sin(a * (2.3 * x + 1.1 * y) + f * 0.7)
                    + 0.7 * sin(a * (-1.7 * x + 2.9 * y) - f * 0.9 + 1.3)
                    + 0.5 * sin(a * (3.1 * x - 2.2 * y) + f * 1.3 + 2.0))
    }

    private func flow(_ p: SIMD2<Double>, fine: Double) -> SIMD2<Double> {
        let h = 0.004
        let dy = (psi(p.x, p.y + h, fine: fine) - psi(p.x, p.y - h, fine: fine)) / (2 * h)
        let dx = (psi(p.x + h, p.y, fine: fine) - psi(p.x - h, p.y, fine: fine)) / (2 * h)
        return SIMD2(dy, -dx)
    }

    // MARK: Surface

    private func height(_ p: SIMD2<Double>, chop: Double) -> Double {
        var h = 0.0
        for d in drops {
            let age = time - d.born
            let v = p - d.origin
            let r = (v.x * v.x + v.y * v.y).squareRoot()
            let a = atan2(v.y, v.x)
            // An uneven front: the radius wobbles round the drop.
            let rr = r * (1 + 0.22 * sin(3 * a + d.wobble.0) + 0.12 * sin(5 * a + d.wobble.1)
                          + 0.08 * sin(2 * a + d.wobble.2 + age * 2))
            let x = rr - 0.34 * age
            h += d.strength * exp(-x * x / 0.014) * exp(-age / 1.0) * sin(x * Self.k)
        }
        // Fast, always-moving chop.
        let t = time
        h += chop * (0.5 * sin(9 * p.x + 4 * p.y + t * 3.1)
                     + 0.4 * sin(-6 * p.x + 10 * p.y + t * 2.6)
                     + 0.3 * sin(12 * p.x - 7 * p.y - t * 3.7))
        return h * 0.02
    }

    // MARK: Colour

    /// A blob of one colour that wanders on its own slow, irregular path.
    private struct Blob {
        var centre: SIMD2<Double>, reach: SIMD2<Double>, rate: SIMD2<Double>, offset: Double
        var size: Double
    }

    /// Different sizes, paths and speeds, so the colours overlap and part in
    /// ever-changing places instead of meeting at one point.
    private static let blobs: [Blob] = [
        Blob(centre: [0.42, 0.62], reach: [0.24, 0.17], rate: [0.31, 0.23], offset: 0.0, size: 0.08),
        Blob(centre: [0.6, 0.36], reach: [0.19, 0.25], rate: [0.19, 0.29], offset: 2.1, size: 0.07),
        Blob(centre: [0.64, 0.64], reach: [0.23, 0.21], rate: [0.26, 0.17], offset: 4.2, size: 0.055),
        Blob(centre: [0.36, 0.38], reach: [0.2, 0.22], rate: [0.22, 0.34], offset: 1.3, size: 0.065),
    ]
    private static let lights: [Blob] = [
        Blob(centre: [0.35, 0.4], reach: [0.2, 0.18], rate: [0.37, 0.27], offset: 0.7, size: 0.014),
        Blob(centre: [0.62, 0.6], reach: [0.22, 0.2], rate: [0.21, 0.33], offset: 3.4, size: 0.011),
    ]

    private static func centre(_ b: Blob, _ t: Double) -> SIMD2<Double> {
        b.centre + b.reach * SIMD2(sin(t * b.rate.x + b.offset), cos(t * b.rate.y + b.offset * 1.7))
    }

    private var rgb: [SIMD3<Double>] = []
    private var whiteRGB = SIMD3<Double>(1, 1, 1)

    private func resolve(_ pal: [Color]) {
        guard pal != palette else { return }
        palette = pal
        let env = EnvironmentValues()
        func rgbOf(_ c: Color) -> SIMD3<Double> {
            let r = c.resolve(in: env)
            return SIMD3(Double(r.red), Double(r.green), Double(r.blue))
        }
        rgb = pal.isEmpty ? [[0.5, 0.5, 0.5]] : pal.prefix(4).map(rgbOf)
        whiteRGB = SIMD3(1, 1, 1) * 0.9 + rgb[0] * 0.1
    }

    /// The colour at a point at time `t`. Each palette colour is a wandering,
    /// never-round blob with its own gradient: a deep, saturated core easing
    /// out to a light tint, and the blobs overlap widely, so their gradients
    /// melt into each other rather than sitting side by side as swatches.
    /// Two drifting patches of white ride on top.
    private func colour(at g: SIMD2<Double>, _ t: Double) -> SIMD3<Double> {
        var sum = SIMD3<Double>(0, 0, 0), total = 0.0, chroma = 0.0
        for (k, c) in rgb.enumerated() {
            let b = Self.blobs[k % Self.blobs.count]
            let d = g - Self.centre(b, t)
            let a = atan2(d.y, d.x)
            let d2 = (d.x * d.x + d.y * d.y) * (1 + 0.35 * sin(2 * a + t * 0.4 + b.offset))
            // Its own tone: deep at the core, a light tint towards the edge.
            let core = exp(-d2 / (b.size * 1.3))
            let tone = Self.light(c) + (Self.deep(c) - Self.light(c)) * pow(core, 0.45)
            // Wide, soft reach so neighbouring gradients overlap and blend.
            let w = exp(-d2 / (b.size * 1.3)) + 0.004
            sum += tone * w; total += w
            chroma += Self.chroma(tone) * w
        }
        var c = sum / total
        // Mixing opposite hues averages towards grey; restore the richness
        // of the colours that went in, so overlaps become new hues, not mud.
        let want = chroma / total, have = Self.chroma(c)
        if have > 0.001 {
            let luma = SIMD3<Double>(repeating: Self.luma(c))
            c = luma + (c - luma) * min(2.5, want / have)
        }
        var lit = 0.0
        for l in Self.lights {
            let d = g - Self.centre(l, t)
            lit += exp(-(d.x * d.x + d.y * d.y) / l.size)
        }
        c += (whiteRGB - c) * min(0.6, lit * 0.5)
        return c
    }

    private static func luma(_ c: SIMD3<Double>) -> Double { 0.3 * c.x + 0.59 * c.y + 0.11 * c.z }

    /// How far a colour sits from grey.
    private static func chroma(_ c: SIMD3<Double>) -> Double {
        let d = c - SIMD3(repeating: luma(c))
        return (d.x * d.x + d.y * d.y + d.z * d.z).squareRoot()
    }

    /// A colour pushed richer: more saturated and a touch deeper.
    private static func deep(_ c: SIMD3<Double>) -> SIMD3<Double> {
        let luma = 0.3 * c.x + 0.59 * c.y + 0.11 * c.z
        let sat = SIMD3(repeating: luma) + (c - SIMD3(repeating: luma)) * 1.6
        return sat * 0.8
    }

    /// The same colour lifted to a soft tint.
    private static func light(_ c: SIMD3<Double>) -> SIMD3<Double> {
        c + (SIMD3(1, 1, 1) - c) * 0.18
    }

    private static func color(_ c: SIMD3<Double>) -> Color {
        Color(.sRGB, red: min(1, max(0, c.x)), green: min(1, max(0, c.y)), blue: min(1, max(0, c.z)))
    }

    // MARK: Step

    /// Advances water and colour to `now`.
    func step(now: TimeInterval, drift t: Double, level: Double, pitch: Double,
              listening: Bool, palette pal: [Color]) -> (points: [SIMD2<Float>], colors: [Color]) {
        let dt = last.map { min(1.0 / 30, max(0, now - $0)) } ?? 0
        last = now
        time += dt
        let target = min(1, level)
        energy += (target - energy) * (1 - exp(-dt / (target > energy ? 0.08 : 0.35)))
        resolve(pal)

        // Voice drops disturbances: one or two a second when talking steadily.
        spawn += dt * energy * (1.4 + 0.8 * pitch)
        while spawn >= 1 {
            spawn -= 1
            let a = Double.random(in: 0..<(2 * .pi)), r = Double.random(in: 0.1...0.28)
            drops.append(Drop(origin: SIMD2(0.5 + r * cos(a), 0.5 + r * sin(a)), born: time,
                              strength: 0.3 + 0.45 * energy,
                              wobble: (.random(in: 0...6.3), .random(in: 0...6.3), .random(in: 0...6.3))))
        }
        drops.removeAll { time - $0.born > 2.6 }
        if drops.count > 7 { drops.removeFirst(drops.count - 7) }

        // The flow never stops; the voice stirs it harder and quicker.
        let stir = 0.1 + energy * (0.08 + 0.05 * pitch) + (listening ? 0.015 : 0)
        phase += dt * (1.1 + energy * (1.4 + 1.2 * pitch))
        let fine = 1 + 0.5 * pitch
        let settle = 1 - exp(-dt / (energy > 0.15 ? 1.1 : 1.0))
        let chop = 0.08 + (listening ? 0.1 : 0) + energy * 0.25

        let light = SIMD2(-0.6, -0.8)
        var outP: [SIMD2<Float>] = []
        var outC: [Color] = []
        outP.reserveCapacity(points.count); outC.reserveCapacity(points.count)
        for k in points.indices {
            let rest = Self.home(k, t)
            if Self.isEdge(k) {
                points[k] = rest
                outP.append(SIMD2(Float(rest.x), Float(rest.y)))
                outC.append(Self.color(colour(at: Self.grid[k], t)))
                continue
            }
            var p = points[k]
            let mid = p + flow(p, fine: fine) * stir * dt * 0.5
            p += flow(mid, fine: fine) * stir * dt
            p += (rest - p) * settle
            p = SIMD2(min(0.97, max(0.03, p.x)), min(0.97, max(0.03, p.y)))
            points[k] = p

            // Refraction through the surface, and a glint where it faces the light.
            let e = 0.01
            let gx = (height(p + SIMD2(e, 0), chop: chop) - height(p - SIMD2(e, 0), chop: chop)) / (2 * e)
            let gy = (height(p + SIMD2(0, e), chop: chop) - height(p - SIMD2(0, e), chop: chop)) / (2 * e)
            let seen = p - SIMD2(gx, gy) * 0.065
            outP.append(SIMD2(Float(min(0.985, max(0.015, seen.x))), Float(min(0.985, max(0.015, seen.y)))))
            // Light and shade on the surface: crests facing the light catch a soft
            // white, the far sides of the waves fall a touch darker.
            let facing = (gx * light.x + gy * light.y) * 2.0
            var c = colour(at: Self.grid[k], t)
            if facing > 0.02 {
                c += (SIMD3(1, 1, 1) - c) * min(0.6, pow(facing, 1.2) * 0.6)
            } else if facing < -0.02 {
                c *= 1 - min(0.22, -facing * 0.25)
            }
            outC.append(Self.color(c))
        }
        return (outP, outC)
    }

    /// The resting mesh (Reduce Motion).
    func still(palette pal: [Color]) -> (points: [SIMD2<Float>], colors: [Color]) {
        resolve(pal)
        return (Self.grid.map { SIMD2(Float($0.x), Float($0.y)) },
                Self.grid.map { Self.color(colour(at: $0, 0)) })
    }
}

/// The signature orb: a lit, grainy sphere of liquid colour, always flowing,
/// whose surface your voice disturbs (see LiquidField).
/// `level` (0...1) is loudness; `pitch` (0 low ... 1 high) how fine and quick
/// the eddies are; `listening` keeps a faint stir going between words.
struct Orb: View {
    var colors: [Color] = Theme.orb
    var level: CGFloat = 0
    var pitch: CGFloat = 0.5
    var listening = false
    var speed: Double = 1
    var grain = true
    var shadow = true

    @State private var liquid = LiquidField()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let epoch = Date()

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let frame = reduceMotion ? liquid.still(palette: colors)
                : liquid.step(now: context.date.timeIntervalSinceReferenceDate,
                              drift: context.date.timeIntervalSince(Self.epoch) * 0.8 * speed,
                              level: Double(level), pitch: Double(pitch), listening: listening,
                              palette: colors)
            MeshGradient(width: LiquidField.n, height: LiquidField.n, points: frame.points,
                         colors: frame.colors, smoothsColors: true)
        }
            // Soft, like colour in water: a light blur sized to the orb.
            .visualEffect { content, proxy in
                content.blur(radius: min(proxy.size.width, proxy.size.height) * 0.018)
            }
            .scaleEffect(1.06)
            .overlay { SphereShading() }
            .overlay { if grain { Grain(opacity: 0.3) } }
            .clipShape(Circle())
            .compositingGroup()
            .shadow(color: shadow ? Theme.brand[3].opacity(0.22) : .clear, radius: 26, y: 14)
            // No spring on level: it changes every frame and is smoothed at
            // the source, so restarting a spring each time would only shudder.
            .scaleEffect(1 + level * 0.03)
            .accessibilityHidden(true)
    }
}

/// The record button: the orb with a white circle in the middle.
struct OrbButton: View {
    enum Mode: Equatable { case idle, recording, saved }

    var mode: Mode = .idle
    var level: CGFloat = 0
    var pitch: CGFloat = 0.5
    /// Leans the orb toward a kind's colours while it guesses.
    var guess: MemoCategory? = nil
    /// The centre button, as a fraction of the orb.
    var core: CGFloat = 0.34
    /// The soft shadow under the orb (off on light backgrounds, where it reads as a glow).
    var shadow = true

    private var colors: [Color] {
        guard let guess else { return Theme.orb }
        return guess.gradient
    }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                // While recording the orb never quite stops: between words it keeps
                // a gentle swirl, as in the reference (about a fifth of its motion
                // while talking).
                Orb(colors: colors, level: mode == .recording ? level : 0, pitch: pitch, listening: mode == .recording,
                    shadow: shadow)
                // A frosted, translucent button; while recording it gives way to the voice itself.
                Circle()
                    #if os(watchOS)
                    .fill(.white.opacity(0.3))  // watchOS material renders grey: plain translucent white
                    #else
                    .fill(.white.opacity(0.2))
                    .background(.ultraThinMaterial, in: Circle())
                    #endif
                    .overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.15)],
                                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1))
                    .shadow(color: .black.opacity(0.1), radius: 6, y: 2)
                    .frame(width: side * core, height: side * core)
                    .scaleEffect(mode == .recording ? 0.3 : 1)
                    .opacity(mode == .recording ? 0 : 1)
                if mode == .recording {
                    // Your voice, live: bars scroll past like a voice memo.
                    VoiceTrace(level: level, pitch: pitch, color: .white)
                        .frame(width: side * core * 0.95, height: side * core * 0.75)
                        .shadow(color: .black.opacity(0.18), radius: 4, y: 1)
                        .transition(.opacity.combined(with: .scale(scale: 0.6)))
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: side * core * 0.4, weight: .semibold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                        .transition(.opacity.combined(with: .scale(scale: 0.6)))
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(.easeInOut(duration: 0.9), value: guess)
        .animation(Theme.bouncy, value: mode)
    }

    private var symbol: String {
        switch mode {
        case .idle: "mic.fill"
        case .recording: "waveform"  // drawn live by VoiceTrace instead
        case .saved: "checkmark"
        }
    }
}

/// A kind's small orb, for rows, chips and badges. Still unless `live`.
struct KindOrb: View {
    let kind: MemoCategory
    var size: CGFloat = 24
    var live = false
    /// Shows the kind's symbol on top in white.
    var symbol = false

    var body: some View {
        ZStack {
            if live {
                Orb(colors: kind.gradient, speed: 0.6, grain: size > 40, shadow: size > 40)
            } else {
                Circle().fill(
                    RadialGradient(
                        colors: kind.gradient,
                        center: UnitPoint(x: 0.32, y: 0.28),
                        startRadius: 0,
                        endRadius: size * 0.9
                    )
                )
                .overlay { if size >= 14 { SphereShading(strength: 0.8).clipShape(Circle()) } }
            }
            if symbol {
                Image(systemName: kind.glyph)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A big, blurred, grainy gradient field: the capture screen's backdrop.
struct GradientWash: View {
    var colors: [Color] = Theme.brand
    var speed: Double = 1

    var body: some View {
        DriftingMesh(colors: colors, speed: speed, reach: 0.3)
            .blur(radius: 40)
            .overlay { Grain(opacity: 0.12) }
            .accessibilityHidden(true)
    }
}

// MARK: - Backdrop

/// The night every iPhone screen sits on: near-black into dusk navy, a brand
/// glow up top, and grain. Static on purpose: it sits under everything, so a
/// live full-screen blur here would cost every frame of every screen.
/// The misty slate-blue screen from the reference: lighter at the top, a pale
/// haze drifting in, and a heavy grain. iPhone everywhere; Watch list pages.
struct MistBackdrop: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                LinearGradient(colors: Theme.mist, startPoint: .top, endPoint: .bottom)
                // Square frame at least the glow's diameter, so it fades out fully.
                RadialGradient(colors: [.white.opacity(0.28), .clear], center: .center, startRadius: 0, endRadius: w * 0.7)
                    .frame(width: w * 1.4, height: w * 1.4)
                    .position(x: w * 0.2, y: w * 0.15)
                Grain(opacity: 0.32)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

struct NightBackdrop: View {
    var glow: Double = 0.55

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                if Theme.isLight {
                    // Misty slate blue, lighter at the top, with a pale haze drifting in.
                    LinearGradient(colors: Theme.mist, startPoint: .top, endPoint: .bottom)
                    // Square frame at least the glow's diameter, so it fades out fully (no cut edge).
                    RadialGradient(colors: [.white.opacity(0.28), .clear], center: .center, startRadius: 0, endRadius: w * 0.7)
                        .frame(width: w * 1.4, height: w * 1.4)
                        .position(x: w * 0.2, y: w * 0.15)
                } else {
                    LinearGradient(colors: [Theme.night[0], Theme.night[1]], startPoint: .top, endPoint: .bottom)
                }
                if glow > 0 {
                    ZStack {
                        RadialGradient(colors: [(Theme.isLight ? Color(hex: "C9CFDC") : Theme.brand[1]).opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: w * 0.6)
                            .frame(width: w * 1.2, height: w * 1.2)
                            .position(x: w * 0.7, y: -w * 0.12)
                        RadialGradient(colors: [(Theme.isLight ? Color(hex: "3E4C66") : Theme.brand[0]).opacity(0.4), .clear], center: .center, startRadius: 0, endRadius: w * 0.45)
                            .frame(width: w, height: w)
                            .position(x: w * 1.05, y: w * 0.2)
                    }
                    .opacity(glow)
                }
                #if os(watchOS)
                if Theme.isLight {
                    // watchOS always draws the clock in white: a deeper glow sits
                    // behind it (top right) so the time stays readable.
                    ZStack {
                        RadialGradient(colors: [MemoCategory.idea.gradient[2].mix(with: .black, by: 0.12), MemoCategory.idea.gradient[2].opacity(0.6), .clear],
                                       center: .center, startRadius: 0, endRadius: w * 0.42)
                            .frame(width: w * 0.95, height: w * 0.7)
                            .position(x: w * 0.82, y: 4)
                        RadialGradient(colors: [MemoCategory.reminder.gradient[2].opacity(0.75), .clear],
                                       center: .center, startRadius: 0, endRadius: w * 0.3)
                            .frame(width: w * 0.7, height: w * 0.5)
                            .position(x: w * 0.55, y: -4)
                    }
                    .blur(radius: 6)
                }
                #endif
                Grain(opacity: Theme.isLight ? 0.32 : 0.14)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

// MARK: - Voice motion: auras, ripples, waves, rising words

/// A shared clock for the moving pieces; frozen under Reduce Motion.
private struct Clock<Content: View>: View {
    var paused = false
    @ViewBuilder var content: (Double) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: paused || reduceMotion)) { context in
            content(reduceMotion ? 2 : context.date.timeIntervalSince(voiceEpoch))
        }
    }
}

private let voiceEpoch = Date()

/// A soft, breathing glow of colour: the presence of a voice. Swells with `level`.
struct Aura: View {
    var colors: [Color] = Theme.brand
    var level: CGFloat = 0
    var blur: CGFloat = 40
    /// How much it breathes on its own, at rest.
    var breath: CGFloat = 0.06

    var body: some View {
        Clock { t in
            DriftingMesh(colors: colors, speed: 0.6, reach: 0.28)
                .clipShape(Circle())
                .blur(radius: blur)
                .scaleEffect(1 + breath * CGFloat(sin(t * 0.9)) + level * 0.35)
                .opacity(0.55 + Double(level) * 0.45)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: level)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Rings of sound spreading out from the centre, quicker and brighter when loud.
struct Ripples: View {
    var level: CGFloat = 0.3
    var color: Color = Theme.fg
    var count = 3
    /// Where rings start, as a fraction of the half-size.
    var inner: CGFloat = 0.45
    var speed: Double = 1

    var body: some View {
        Clock { t in
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let half = min(size.width, size.height) / 2
                for i in 0..<count {
                    var k = (t * 0.45 * speed + Double(i) / Double(count)).truncatingRemainder(dividingBy: 1)
                    if k < 0 { k += 1 }
                    let r = half * (inner + (1 - inner) * CGFloat(k))
                    let fade = (1 - k) * (1 - k)
                    let a = fade * (0.18 + Double(level) * 0.55)
                    ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                               with: .color(color.opacity(a)), lineWidth: 0.8 + level * 1.6)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Ribbons of a voice: a few gradient sine lines, tapered at the ends, that
/// rise with loudness. Blurred copies underneath give them a glow.
struct VoiceWaves: View {
    var level: CGFloat = 0.3
    var colors: [Color] = Theme.brand
    var lines = 4
    var speed: Double = 1
    var thickness: CGFloat = 2
    var glow = true

    var body: some View {
        Clock { t in
            ZStack {
                if glow {
                    ribbons(t).blur(radius: 8).opacity(0.8)
                }
                ribbons(t)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: level)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func ribbons(_ t: Double) -> some View {
        Canvas { ctx, size in
            let w = size.width, mid = size.height / 2
            let gradient = Gradient(colors: colors.isEmpty ? [.white] : colors)
            for i in 0..<lines {
                let fi = Double(i)
                let amp = Double(size.height) * 0.42 * (0.12 + Double(level) * 0.88) * (1 - fi * 0.16)
                let freq = 1.4 + fi * 0.45
                let phase = t * speed * (1.6 + fi * 0.35) + fi * 1.7
                var p = Path()
                var x: CGFloat = 0
                while x <= w {
                    let u = Double(x / w)
                    let envelope = pow(sin(.pi * u), 2)
                    let y = mid + CGFloat(amp * envelope * (sin(u * .pi * 2 * freq + phase) * 0.75 + sin(u * .pi * 5 * freq - phase * 1.3) * 0.25))
                    if x == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                    x += 3
                }
                ctx.stroke(p, with: .linearGradient(gradient, startPoint: .zero, endPoint: CGPoint(x: w, y: 0)),
                           style: StrokeStyle(lineWidth: thickness * (1 - fi * 0.15), lineCap: .round))
            }
        }
    }
}

/// A recorded voice drawn as soft bars; the played part lights up.
struct VoiceprintBars: View {
    var levels: [CGFloat]
    var progress: Double = 0
    var bars = 28
    var lit: [Color] = [Theme.brand[2], Theme.brand[1]]
    var dim: Color = Theme.fg.opacity(0.25)

    private var samples: [CGFloat] {
        guard !levels.isEmpty else { return Array(repeating: 0.15, count: bars) }
        return (0..<bars).map { b in
            let lo = b * levels.count / bars, hi = max(lo + 1, (b + 1) * levels.count / bars)
            let slice = levels[lo..<min(hi, levels.count)]
            return max(0.08, (slice.max() ?? 0))
        }
    }

    var body: some View {
        GeometryReader { geo in
            let gap: CGFloat = 2
            let w = max(1, (geo.size.width - gap * CGFloat(bars - 1)) / CGFloat(bars))
            HStack(alignment: .center, spacing: gap) {
                ForEach(Array(samples.enumerated()), id: \.offset) { i, v in
                    let played = Double(i) / Double(bars) < progress
                    Capsule()
                        .fill(played ? AnyShapeStyle(LinearGradient(colors: lit, startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(dim))
                        .frame(width: w, height: max(w, geo.size.height * v))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(.linear(duration: 0.1), value: progress)
        .accessibilityHidden(true)
    }
}

/// Snippets of speech drifting up and fading, like words leaving a mouth.
struct RisingWords: View {
    var words: [String]
    var color: Color = .white
    var speed: Double = 1

    var body: some View {
        Clock { t in
            GeometryReader { geo in
                ZStack {
                    ForEach(Array(words.enumerated()), id: \.offset) { i, word in
                        let n = Double(max(words.count, 1))
                        let k = ((t * 0.09 * speed + Double(i) / n).truncatingRemainder(dividingBy: 1))
                        let x = geo.size.width * (0.2 + 0.6 * ((Double(i) * 0.37).truncatingRemainder(dividingBy: 1)))
                        let y = geo.size.height * (1 - k)
                        Text(word)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(color)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(color.opacity(0.08)))
                            .overlay(Capsule().strokeBorder(color.opacity(0.18), lineWidth: 1))
                            .blur(radius: k > 0.8 ? (k - 0.8) * 20 : 0)
                            .opacity(sin(.pi * k))
                            .position(x: x, y: y)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The live voice in the orb's centre: a row of rounded bars that stay put
/// and are generated by your voice as you speak. Each bar rises and falls
/// with loudness, its own share shifting from moment to moment, and the
/// pitch moves where the tallest bars sit (low voice left, high voice right).
/// Silence settles them to small dots.
struct VoiceTrace: View {
    var level: CGFloat
    var pitch: CGFloat = 0.5
    var color: Color = .black
    var count = 7

    @State private var bars = Bars()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    final class Bars {
        var heights: [Double] = []
        var last: TimeInterval?
    }

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let h = advance(context.date.timeIntervalSinceReferenceDate)
            Canvas { ctx, size in
                let gap = size.width / CGFloat(count)
                let barW = max(2, gap * 0.5)
                for (i, v) in h.enumerated() {
                    let x = CGFloat(i) * gap + gap / 2
                    let bh = max(barW, CGFloat(v) * size.height)
                    let rect = CGRect(x: x - barW / 2, y: (size.height - bh) / 2, width: barW, height: bh)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: barW / 2), with: .color(color))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func advance(_ now: TimeInterval) -> [Double] {
        if bars.heights.count != count { bars.heights = Array(repeating: 0, count: count) }
        let dt = bars.last.map { min(1.0 / 20, max(0, now - $0)) } ?? 0
        bars.last = now
        let lvl = Double(min(1, level)), p = Double(pitch)
        // Where the voice "sits" across the row follows the pitch.
        let centre = 0.25 + 0.5 * p
        for i in 0..<count {
            let x = (Double(i) + 0.5) / Double(count)
            let bell = exp(-pow(x - centre, 2) / 0.09)
            // Each bar has its own quick, changing share of the sound.
            let t = now * (7 + 4 * p)
            let jitter = 0.55 + 0.45 * (0.5 + 0.5 * sin(t + Double(i) * 2.39))
                                     * (0.5 + 0.5 * sin(t * 1.37 + Double(i) * 4.1 + 1.0))
            let target = lvl * (0.35 + 0.75 * bell) * jitter * 1.25
            // Snap up with the voice, fall back a little slower.
            let k = target > bars.heights[i] ? 0.035 : 0.09
            bars.heights[i] += (target - bars.heights[i]) * (1 - exp(-dt / k))
        }
        return bars.heights.map { min(1, $0) }
    }
}

// MARK: - Onboarding colour field

/// A grainy, abstract field of category colour behind the first and last
/// onboarding pages (iPhone) and the Watch intro: a warped colour mesh, so the colours sweep into each
/// other in irregular shapes rather than sitting as round blobs. Deep enough
/// that white type reads on it.
struct ColorField: View {
    enum Style { case first, last }
    let style: Style

    /// 4×4 control points, pushed off the grid so the bands bend and swell.
    private static let points: [SIMD2<Float>] = [
        [0, 0], [0.38, 0], [0.7, 0], [1, 0],
        [0, 0.27], [0.52, 0.2], [0.84, 0.36], [1, 0.22],
        [0, 0.58], [0.24, 0.66], [0.62, 0.5], [1, 0.7],
        [0, 1], [0.4, 1], [0.66, 1], [1, 1],
    ]

    private var colors: [Color] {
        switch style {
        case .first:
            // Todo green with sweeps of reminder coral.
            let g0 = MemoCategory.todo.gradient[2].mix(with: .black, by: 0.4)
            let g1 = MemoCategory.todo.gradient[2].mix(with: .black, by: 0.15)
            let g2 = MemoCategory.todo.gradient[2]
            let g3 = MemoCategory.todo.gradient[2].mix(with: MemoCategory.todo.gradient[1], by: 0.3)
            let c = MemoCategory.reminder.gradient[2]
            let a = c.mix(with: MemoCategory.reminder.gradient[1], by: 0.35)
            return [c, c, g1, g0,
                    c, g1, g2, a,
                    g1, g2, a, a,
                    a, g3, g2, g1]
        case .last:
            // Idea violet with sweeps of reminder coral.
            let v0 = MemoCategory.idea.gradient[2].mix(with: .black, by: 0.42)
            let v1 = MemoCategory.idea.gradient[2].mix(with: .black, by: 0.18)
            let v2 = MemoCategory.idea.gradient[2]
            let c = MemoCategory.reminder.gradient[2]
            let a = c.mix(with: MemoCategory.reminder.gradient[1], by: 0.35)
            return [v0, v1, c, c,
                    v1, v0, v1, c,
                    a, v1, v2, v1,
                    v1, v2, a, v1]
        }
    }

    var body: some View {
        MeshGradient(width: 4, height: 4, points: Self.points, colors: colors, smoothsColors: true)
            // A darker floor so the type and buttons always read.
            .overlay { LinearGradient(colors: [.clear, .black.opacity(0.28)], startPoint: .center, endPoint: .bottom) }
            .overlay { Grain(opacity: 0.5) }
            .overlay { Grain(opacity: 0.3).scaleEffect(1.7) }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
