//
//  Components.swift
//  Utter
//
//  Small shared pieces: chips, kind badges, pills, labels, the reveal transition.
//

import SwiftUI

/// A small grey label over a section, optionally led by an icon.
struct Eyebrow: View {
    let text: String
    var icon: String? = nil
    var color: Color = Theme.text2

    init(_ text: String, icon: String? = nil, color: Color = Theme.text2) {
        self.text = text
        self.icon = icon
        self.color = color
    }

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon).font(.system(size: 12))
            }
            Text(text)
                .font(.system(size: 13, weight: .medium))
        }
        .foregroundStyle(color)
    }
}

/// A kind's orb, with a tick on it when done.
struct CategoryBadge: View {
    let category: MemoCategory
    var size: CGFloat = 30
    var filled = true
    var done = false

    var body: some View {
        KindOrb(kind: category, size: size, symbol: !done && size >= 28)
            .opacity(filled ? 1 : 0.45)
            .overlay {
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
    }
}

/// A selectable pill: white with a hairline, solid when selected.
struct Chip: View {
    let title: String
    var count: Int? = nil
    /// Shows this kind's mini orb before the title.
    var kind: MemoCategory? = nil
    let selected: Bool
    var namespace: Namespace.ID
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let kind {
                    KindOrb(kind: kind, size: 12)
                }
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.system(size: 13))
                        .monospacedDigit()
                        .opacity(0.5)
                        .contentTransition(.numericText())
                }
            }
            .foregroundStyle(selected ? Theme.fg : Theme.text2)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .glass(selected ? .selected : .plain, in: Capsule())
            .animation(Theme.snappy, value: selected)
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A round glass icon button, like a card's corner control.
struct CircleIconButton: View {
    let systemName: String
    var size: CGFloat = 40
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.4))
                .foregroundStyle(Theme.fg)
                .frame(width: size, height: size)
                .glass(in: Circle())
        }
        .buttonStyle(PressableStyle(scale: 0.88))
    }
}

/// "Are you sure?" for anything that throws away a thought.
struct ConfirmDeleteSheet: View {
    var title = "delete this thought?"
    let text: String
    var category: MemoCategory? = nil
    var confirmTitle = "delete"
    let onConfirm: () -> Void

    @State private var appeared = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: Icon.delete)
                .font(.system(size: 22))
                .foregroundStyle(Theme.danger)
                .frame(width: 56, height: 56)
                .background(Circle().fill(Theme.danger.opacity(0.1)))
                .padding(.top, 28)

            Text(title)
                .font(Theme.display(24))
                .tracking(-0.4)
                .foregroundStyle(Theme.fg)

            HStack(alignment: .top, spacing: 10) {
                if let category {
                    KindOrb(kind: category, size: 20)
                }
                Text("\u{201C}\(text)\u{201D}")
                    .font(Theme.body)
                    .foregroundStyle(Theme.text2)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.sunken))

            Text("you can't get it back.")
                .font(Theme.caption)
                .foregroundStyle(Theme.text2)

            Spacer(minLength: 0)

            HStack(spacing: 12) {
                Button { dismiss() } label: {
                    Text("keep it")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Theme.fg)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .glass(in: Capsule())
                }
                .buttonStyle(PressableStyle())

                Button {
                    onConfirm()
                    dismiss()
                } label: {
                    PrimaryPill(title: confirmTitle, fill: Theme.danger)
                }
                .buttonStyle(PressableStyle())
            }
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
        .presentationDetents([.height(420)])
        .presentationBackground(Theme.bg)
        .presentationCornerRadius(36)
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.warning, trigger: appeared)
        .onAppear { appeared = true }
    }
}

/// Springy press feedback for any button.
struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.94

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Full-width bright glass capsule: the primary action.
struct PrimaryPill: View {
    let title: String
    var systemImage: String? = nil
    /// Kept for older call sites.
    var inverted = false
    /// Tints the glass (e.g. red for delete).
    var fill: Color? = nil

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
            if let systemImage { Image(systemName: systemImage) }
        }
        .font(.system(size: 17, weight: .medium))
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .glass(.primary, tint: fill, in: Capsule())
    }
}

// MARK: - Circular reveal transition

private struct RevealModifier: ViewModifier {
    let progress: CGFloat
    let anchor: UnitPoint

    func body(content: Content) -> some View {
        content.mask {
            GeometryReader { geo in
                let reach = hypot(geo.size.width, geo.size.height) * 1.05
                Circle()
                    .frame(width: max(1, reach * 2 * progress), height: max(1, reach * 2 * progress))
                    .position(x: geo.size.width * anchor.x, y: geo.size.height * anchor.y)
            }
            .ignoresSafeArea()
        }
    }
}

extension AnyTransition {
    /// Grows the view out of a point as an expanding circle.
    static func reveal(from anchor: UnitPoint) -> AnyTransition {
        .modifier(
            active: RevealModifier(progress: 0, anchor: anchor),
            identity: RevealModifier(progress: 1, anchor: anchor)
        )
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Reads the live voice level for its content without re-rendering its parent.
struct LiveLevel<Content: View>: View {
    @ObservedObject var meter: VoiceLevel
    @ViewBuilder let content: (_ level: CGFloat, _ pitch: CGFloat) -> Content

    var body: some View { content(meter.value, meter.pitch) }
}
