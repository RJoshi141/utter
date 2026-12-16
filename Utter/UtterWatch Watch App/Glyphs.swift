//
//  Glyphs.swift
//  Utter
//
//  Hand-drawn category icons: chunky, round-capped, slightly soft, so they sit
//  naturally on the blobs. Drawn in a unit square (y down) and scaled to fit.
//  Mirrored from the iPhone target (Utter/DesignSystem/Glyphs.swift) — keep in sync.
//

import SwiftUI

enum GlyphKind {
    case todo, reminder, idea, note, thought, check
}

extension MemoCategory {
    var glyphKind: GlyphKind {
        switch self {
        case .todo: .todo
        case .reminder: .reminder
        case .idea: .idea
        case .note: .note
        }
    }
}

struct Glyph: Shape {
    let kind: GlyphKind

    init(_ kind: GlyphKind) { self.kind = kind }

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height)
        let origin = CGPoint(x: rect.midX - s / 2, y: rect.midY - s / 2)
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + x * s, y: origin.y + y * s)
        }
        func stroked(_ path: Path, _ width: CGFloat) -> Path {
            path.strokedPath(StrokeStyle(lineWidth: s * width, lineCap: .round, lineJoin: .round))
        }
        /// Fill merged with a round-joined outline, which softens every corner.
        func softened(_ path: Path, _ width: CGFloat) -> Path {
            path.union(stroked(path, width))
        }

        switch kind {
        case .todo, .check:
            // A plump, bouncy tick.
            var p = Path()
            p.move(to: pt(0.2, 0.55))
            p.addQuadCurve(to: pt(0.42, 0.75), control: pt(0.3, 0.68))
            p.addQuadCurve(to: pt(0.8, 0.27), control: pt(0.56, 0.46))
            return stroked(p, kind == .check ? 0.18 : 0.17)

        case .reminder:
            // A wobbly bell caught mid-ring: tilted, clapper swung out,
            // with two ring lines beside it.
            var bell = Path()
            bell.move(to: pt(0.46, 0.2))
            bell.addCurve(to: pt(0.7, 0.52), control1: pt(0.63, 0.19), control2: pt(0.69, 0.34))
            bell.addCurve(to: pt(0.82, 0.71), control1: pt(0.71, 0.62), control2: pt(0.83, 0.63))
            bell.addQuadCurve(to: pt(0.11, 0.69), control: pt(0.47, 0.82))
            bell.addCurve(to: pt(0.22, 0.5), control1: pt(0.1, 0.61), control2: pt(0.22, 0.6))
            bell.addCurve(to: pt(0.46, 0.2), control1: pt(0.22, 0.31), control2: pt(0.3, 0.2))
            bell.closeSubpath()
            let clapper = Path(ellipseIn: CGRect(origin: pt(0.4, 0.76), size: CGSize(width: 0.17 * s, height: 0.15 * s)))
            let nub = Path(ellipseIn: CGRect(origin: pt(0.4, 0.1), size: CGSize(width: 0.12 * s, height: 0.12 * s)))
            var rings = Path()
            rings.move(to: pt(0.84, 0.3))
            rings.addQuadCurve(to: pt(0.92, 0.48), control: pt(0.91, 0.36))
            rings.move(to: pt(0.78, 0.14))
            rings.addQuadCurve(to: pt(0.9, 0.22), control: pt(0.85, 0.15))
            let tilt = CGAffineTransform(translationX: pt(0.5, 0.5).x, y: pt(0.5, 0.5).y)
                .rotated(by: -0.2)
                .translatedBy(x: -pt(0.5, 0.5).x, y: -pt(0.5, 0.5).y)
            let body = softened(bell, 0.06).union(clapper).union(nub).applying(tilt)
            return body.union(stroked(rings, 0.075))

        case .idea:
            // A round light bulb with a shine cut out, a two-line screw base
            // and two little rays.
            var bulb = Path()
            bulb.move(to: pt(0.37, 0.66))
            bulb.addCurve(to: pt(0.5, 0.1), control1: pt(0.18, 0.52), control2: pt(0.2, 0.1))
            bulb.addCurve(to: pt(0.63, 0.66), control1: pt(0.8, 0.1), control2: pt(0.82, 0.52))
            bulb.addQuadCurve(to: pt(0.37, 0.66), control: pt(0.5, 0.7))
            bulb.closeSubpath()
            var shine = Path()
            shine.move(to: pt(0.36, 0.42))
            shine.addQuadCurve(to: pt(0.45, 0.24), control: pt(0.35, 0.28))
            var base = Path()
            base.move(to: pt(0.39, 0.79)); base.addLine(to: pt(0.61, 0.79))
            base.move(to: pt(0.43, 0.91)); base.addLine(to: pt(0.57, 0.91))
            var rays = Path()
            rays.move(to: pt(0.1, 0.2)); rays.addLine(to: pt(0.15, 0.25))
            rays.move(to: pt(0.9, 0.2)); rays.addLine(to: pt(0.85, 0.25))
            return softened(bulb, 0.06)
                .subtracting(stroked(shine, 0.07))
                .union(stroked(base, 0.1))
                .union(stroked(rays, 0.08))

        case .note:
            // Three wavy handwriting lines, the last one short.
            var p = Path()
            let lines: [(y: CGFloat, end: CGFloat)] = [(0.28, 0.84), (0.5, 0.84), (0.72, 0.56)]
            for (i, line) in lines.enumerated() {
                let start: CGFloat = 0.16
                let mid = (start + line.end) / 2
                let wobble: CGFloat = i.isMultiple(of: 2) ? 0.045 : -0.045
                p.move(to: pt(start, line.y))
                p.addQuadCurve(to: pt(mid, line.y), control: pt((start + mid) / 2, line.y - wobble))
                p.addQuadCurve(to: pt(line.end, line.y), control: pt((mid + line.end) / 2, line.y + wobble))
            }
            return stroked(p, 0.13)

        case .thought:
            // A mini speech blob with a soft tail.
            let bubble = BlobShape(phase: 1.9, amplitude: 0.06)
                .path(in: CGRect(origin: pt(0.08, 0.06), size: CGSize(width: 0.86 * s, height: 0.76 * s)))
            var tail = Path()
            tail.move(to: pt(0.22, 0.66))
            tail.addQuadCurve(to: pt(0.1, 0.94), control: pt(0.2, 0.84))
            tail.addQuadCurve(to: pt(0.46, 0.76), control: pt(0.3, 0.9))
            tail.closeSubpath()
            return bubble.union(softened(tail, 0.06))
        }
    }
}
