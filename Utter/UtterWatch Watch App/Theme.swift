//
//  Theme.swift
//  Utter
//
//  The utter. design system: ink, paper, a few greys, and quiet category tints.
//  Mirrored from the iPhone target (Utter/DesignSystem/Theme.swift) — keep in sync.
//

import SwiftUI

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r, g, b: UInt64
        switch hex.count {
        case 6: (r, g, b) = (int >> 16, int >> 8 & 0xFF, int & 0xFF)
        default: (r, g, b) = (255, 255, 255)
        }
        self.init(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: 1)
    }
}

enum Theme {
    // Palette
    static let ink = Color.black
    static let paper = Color.white
    static let raised = Color(hex: "0E0E0E")
    static let surface = Color(hex: "1A1A1A")
    static let muted = Color(hex: "8A8A8A")
    /// Destructive actions only (delete, toss): lobster pink.
    static let danger = Color(hex: "DA544F")
    static let hairline = Color.white.opacity(0.08)

    // Type
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black, design: .rounded)
    }

    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    // Motion
    static let snappy = Animation.snappy(duration: 0.32)
    static let bouncy = Animation.bouncy(duration: 0.5, extraBounce: 0.12)
}

/// App-wide iconography. SF Symbols, always set heavy and rounded to sit with the blob.
enum Icon {
    static let thought = "bubble.left.fill"
    static let thoughts = "bubble.left.and.bubble.right.fill"
    static let streak = "flame.fill"
    static let peak = "clock.fill"
    static let done = "checkmark.seal.fill"
    static let watch = "applewatch"
    static let delete = "trash.fill"
}

extension MemoCategory {
    /// Pastel pops on ink. Validated: normal-vision ΔE ≥ 15 on #0E0E0E; colorblind
    /// separation is weak, so a category always shows its glyph and name too.
    var tint: Color {
        switch self {
        case .todo:     Color(hex: "5FAB50") // sage green
        case .reminder: Color(hex: "EBB644") // sunflower gold
        case .idea:     Color(hex: "B980E4") // bright lavender
        case .note:     Color(hex: "4DB2DA") // bright sky
        }
    }

    var glyph: String {
        switch self {
        case .todo:     "checkmark"
        case .reminder: "bell.fill"
        case .idea:     "lightbulb.fill"
        case .note:     "text.quote"
        }
    }

    /// Each category gets its own frozen blob silhouette for badges.
    var blobPhase: Double {
        switch self {
        case .todo: 0.4
        case .reminder: 1.9
        case .idea: 3.3
        case .note: 4.8
        }
    }

    var label: String { rawValue }

    var plural: String {
        switch self {
        case .todo: "todos"
        case .reminder: "reminders"
        case .idea: "ideas"
        case .note: "notes"
        }
    }
}
