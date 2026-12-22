//
//  Theme.swift
//  Utter
//
//  The utter. design system: warm paper, frosted glass, ink text, and colour
//  that lives in the gradient orbs and the kind-coloured cards. The iPhone is
//  light; the Watch is true black.
//  Identical in both targets (UtterWatch Watch App/Theme.swift) — keep in sync.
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
    // MARK: Surfaces and text, by role
    #if os(watchOS)
    /// The Watch is true black.
    static let bg = Color.black
    /// Raised cards and rows.
    static let card = Color(hex: "1C1C1E")
    /// Wells, unselected pills, fields.
    static let sunken = Color(hex: "2C2C2E")
    /// Primary text and the "solid" fill of primary buttons.
    static let fg = Color.white
    // Translucent white so secondary text reads on both black and the misty pages.
    static let text2 = Color.white.opacity(0.72)
    static let text3 = Color.white.opacity(0.45)
    static let hairline = Color.white.opacity(0.1)
    static let shadow = Color.clear
    #else
    /// Light: warm paper, ink text, frosted white glass.
    /// Solid stand-in for the backdrop (sheets, fades, text on colour).
    static let bg = Color(hex: "F6F4F1")
    static let card = Color.white.opacity(0.75)
    static let sunken = Color.black.opacity(0.05)
    static let fg = Color(hex: "16161A")
    static let text2 = Color(hex: "16161A").opacity(0.58)
    static let text3 = Color(hex: "16161A").opacity(0.36)
    static let hairline = Color.black.opacity(0.08)
    static let shadow = Color.black.opacity(0.06)
    #endif

    /// The iPhone screen: a grainy, misty slate blue (top to bottom). Cards on it
    /// are solid white with ink text; text straight on it is white.
    static let mist: [Color] = [Color(hex: "A7B2C3"), Color(hex: "71819A"), Color(hex: "4A586F")]
    /// Thoughts are cards filled with their kind's colour, white text, no tag
    /// or orb: on iPhone, and on the Watch's misty list pages.
    static let solidThoughts = true

    /// Text that sits straight on the backdrop (titles, the wordmark, captions).
    static let onBg: Color = isLight ? .white : fg
    static let onBg2: Color = isLight ? .white.opacity(0.74) : text2

    /// The iPhone app is light; the Watch is black.
    #if os(watchOS)
    static let isLight = false
    #else
    static let isLight = true
    #endif

    /// Destructive actions only (delete, toss).
    static let danger = Color(hex: "DA544F")

    /// The brand orb: steel sky, ember orange, warm peach and deep navy —
    /// light falling on a sphere at golden hour.
    static let brand: [Color] = [
        Color(hex: "9CC6EA"), Color(hex: "F08236"), Color(hex: "F6C9A4"), Color(hex: "1E2A3B"),
    ]

    /// The orb: every kind of thought in one body of colour (todo green,
    /// reminder apricot, idea lilac, note blue), with white moving through it.
    /// Each kind's deep tone, lifted a little, so the colour stays rich next to the white.
    /// Idea's violet is kept pure (no lift) so it holds its own beside the white.
    static var orb: [Color] {
        MemoCategory.allCases.map { $0 == .idea ? $0.gradient[2] : $0.gradient[2].mix(with: $0.gradient[1], by: 0.25) }
    }

    /// The night scene behind onboarding: near-black into dusk navy.
    static let night: [Color] = [Color(hex: "0B0D11"), Color(hex: "151B25"), Color(hex: "2A3444")]

    // MARK: Type (SF Pro; scales with Dynamic Type)
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .medium)
    }

    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    /// Big, bold, stacked: for posters and first impressions.
    static func poster(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold)
    }

    static let title = Font.system(.title, weight: .medium)
    static let headline = Font.system(.body, weight: .medium)
    static let body = Font.system(.body)
    static let caption = Font.system(.footnote)

    // MARK: Shape
    static let radius: CGFloat = 24

    // MARK: Motion
    static let snappy = Animation.snappy(duration: 0.32)
    static let bouncy = Animation.bouncy(duration: 0.5, extraBounce: 0.08)
    static let smooth = Animation.smooth(duration: 0.45)
}

/// App-wide iconography: plain SF Symbols, regular weight.
enum Icon {
    static let thought = "bubble.left"
    static let thoughts = "bubble.left.and.bubble.right"
    static let streak = "flame"
    static let peak = "clock"
    static let done = "checkmark.circle"
    static let watch = "applewatch"
    static let delete = "trash"
}

extension MemoCategory {
    /// The kind's mid-tone, for charts and small marks. Text never wears it.
    var tint: Color {
        switch self {
        case .todo:     Color(hex: "7FBA9C")
        case .reminder: Color(hex: "EDA97F")
        case .idea:     Color(hex: "AE98EA")
        case .note:     Color(hex: "8DB2D6")
        }
    }

    /// Light → deep: the kind's own soft orb.
    var gradient: [Color] {
        switch self {
        case .todo:     [Color(hex: "DCEFD2"), Color(hex: "B8D8A8"), Color(hex: "4E9C8F")]
        case .reminder: [Color(hex: "FCEBCB"), Color(hex: "F6D29B"), Color(hex: "E58A6B")]
        case .idea:     [Color(hex: "EEE6FC"), Color(hex: "D6C6F5"), Color(hex: "8A6FE0")]
        case .note:     [Color(hex: "E8F4FA"), Color(hex: "CFE6F2"), Color(hex: "5C86B8")]
        }
    }

    var glyph: String {
        switch self {
        case .todo:     "checkmark"
        case .reminder: "bell"
        case .idea:     "lightbulb"
        case .note:     "text.quote"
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

/// How bright a piece of glass is.
enum GlassLevel { case plain, selected, primary }

/// A solid card: big soft corners and a hairline. Used for filled (selected) states.
struct CardBackground: View {
    var radius: CGFloat = Theme.radius
    var fill: Color = Theme.card

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(fill)
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
            .shadow(color: Theme.shadow, radius: 2, y: 1)
    }
}

extension View {
    /// Cards are glass over the night; pass `fill` for a solid card instead.
    @ViewBuilder
    func card(radius: CGFloat = Theme.radius, fill: Color? = nil) -> some View {
        if let fill {
            background(CardBackground(radius: radius, fill: fill))
        } else {
            // The one card: frosted white glass with a soft shadow (solid white on the Watch).
            glass(in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                .shadow(color: Theme.shadow, radius: 14, y: 6)
        }
    }

    /// Every control is glass. Plain for most; `.selected` and `.primary` are
    /// the same glass, just brighter. `tint` colours it (e.g. danger).
    @ViewBuilder
    func glass<S: Shape>(_ level: GlassLevel = .plain, tint: Color? = nil, in shape: S) -> some View {
        #if os(watchOS)
        // watchOS renders clear glass grey on a light screen: plain surfaces are solid white there.
        if Theme.isLight && level == .plain && tint == nil {
            background(shape.fill(.white.opacity(0.92)))
                .shadow(color: Theme.shadow, radius: 6, y: 3)
        } else {
            liquidGlass(level, tint: tint, in: shape)
        }
        #else
        liquidGlass(level, tint: tint, in: shape)
        #endif
    }

    private func liquidGlass<S: Shape>(_ level: GlassLevel, tint: Color?, in shape: S) -> some View {
        // On light, plain glass is frosted white, selected is a light ink wash,
        // and primary is solid ink so its white label reads.
        let fallback: Color = Theme.isLight
            ? (level == .plain ? .white.opacity(0.92) : level == .selected ? Theme.fg.opacity(0.1) : Theme.fg.opacity(0.92))
            : .white.opacity(level == .plain ? 0.04 : level == .selected ? 0.22 : 0.3)
        // A tinted primary (delete, send) is near-solid on light so it reads at full strength.
        let tinted = tint?.opacity(Theme.isLight && level == .primary ? 0.95 : 0.45)
        return glassEffect(.regular.tint(tinted ?? fallback), in: shape)
    }

    /// A thought on glass, tinted by its kind, with a faint glow of that colour.
    /// A choice among several (filters, kinds, days, times). iPhone, on the misty
    /// backdrop: outlined see-through with white text, solid white with ink text
    /// when chosen. Watch: glass.
    @ViewBuilder
    func pick<S: InsettableShape>(selected: Bool, in shape: S) -> some View {
        if Theme.isLight {
            foregroundStyle(selected ? Theme.fg : .white)
                .outlinePill(selected: selected, in: shape)
        } else {
            foregroundStyle(selected ? Theme.fg : Theme.text2)
                .glass(selected ? .selected : .plain, in: shape)
        }
    }

    /// The pill from the misty screens: see-through with a thin white outline,
    /// or solid white when chosen. Sets no text colour.
    func outlinePill<S: InsettableShape>(selected: Bool, in shape: S) -> some View {
        background(shape.fill(selected ? Color.white : Color.white.opacity(0.06)))
            .overlay(shape.strokeBorder(.white.opacity(selected ? 0 : 0.55), lineWidth: 1))
    }

    /// The misty backdrop behind a sheet (iPhone), or the plain screen colour.
    @ViewBuilder
    func sheetBackdrop() -> some View {
        if Theme.isLight {
            presentationBackground { NightBackdrop(glow: 0.4) }
        } else {
            presentationBackground(Theme.bg)
        }
    }

    /// A thought's surface: on iPhone, a card filled with the kind's colour (the
    /// tag colour, deep to slightly lighter); kind-tinted glass on the Watch.
    @ViewBuilder
    func thoughtSurface(_ kind: MemoCategory, radius: CGFloat = 24, glow: Bool = true) -> some View {
        if Theme.solidThoughts {
            background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(colors: [kind.gradient[2], kind.gradient[2].mix(with: kind.gradient[1], by: 0.3)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(Grain(opacity: 0.12).clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)))
            )
            .shadow(color: kind.gradient[2].opacity(glow ? 0.28 : 0.1), radius: 14, y: 6)
        } else {
            thoughtGlass(kind, radius: radius, glow: glow)
        }
    }

    func thoughtGlass(_ kind: MemoCategory, radius: CGFloat = 24, glow: Bool = true) -> some View {
        glassEffect(.regular.tint(kind.gradient[2].opacity(0.22)), in: .rect(cornerRadius: radius))
            .shadow(color: kind.gradient[2].opacity(glow ? 0.3 : 0), radius: 16, y: 6)
    }
}
