//
//  SpeechBubble.swift
//  UtterWatch Watch App
//
//  A soft speech bubble for the Today timeline: generously rounded, with the
//  corner nearest the time rail pinched and a little tail curling toward it.
//  Mirrored from the iPhone target (Utter/DesignSystem/SpeechBubble.swift) — keep in sync.
//

import SwiftUI

struct SpeechBubble: Shape {
    var radius: CGFloat = 22
    var tail: CGFloat = 8

    func path(in rect: CGRect) -> Path {
        let body = UnevenRoundedRectangle(
            topLeadingRadius: radius * 0.35,
            bottomLeadingRadius: radius,
            bottomTrailingRadius: radius,
            topTrailingRadius: radius,
            style: .continuous
        ).path(in: rect)

        // A small curled tail at the top-left, pointing back at the rail.
        var tip = Path()
        tip.move(to: CGPoint(x: rect.minX + 2, y: rect.minY + tail * 2.4))
        tip.addQuadCurve(
            to: CGPoint(x: rect.minX - tail, y: rect.minY + tail * 0.4),
            control: CGPoint(x: rect.minX - tail * 0.2, y: rect.minY + tail * 1.6)
        )
        tip.addQuadCurve(
            to: CGPoint(x: rect.minX + tail * 2, y: rect.minY + 1),
            control: CGPoint(x: rect.minX + tail * 0.4, y: rect.minY - tail * 0.1)
        )
        tip.closeSubpath()
        return body.union(tip)
    }
}
