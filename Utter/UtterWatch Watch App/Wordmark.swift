//
//  Wordmark.swift
//  Utter
//
//  Identical in both targets — keep in sync.
//

import SwiftUI

/// Lowercase "utter" with a tiny drifting orb for its full stop.
struct Wordmark: View {
    var size: CGFloat = 30
    var color: Color = Theme.fg

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: size * 0.05) {
            Text("utter")
                .font(.system(size: size, weight: .medium))
                .tracking(-size * 0.03)
                .foregroundStyle(color)
            Orb(grain: false, shadow: false)
                .frame(width: size * 0.24, height: size * 0.24)
                .alignmentGuide(.lastTextBaseline) { d in d[.bottom] - size * 0.01 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("utter")
    }
}
