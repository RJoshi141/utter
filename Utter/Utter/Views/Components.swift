//
//  Components.swift
//  Utter
//
//  Small shared pieces: category chips, glyph badges, labels, the reveal transition.
//

import SwiftUI

/// Uppercase, tracked micro-label, optionally led by an icon.
struct Eyebrow: View {
    let text: String
    var icon: String? = nil
    var color: Color = Theme.muted

    init(_ text: String, icon: String? = nil, color: Color = Theme.muted) {
        self.text = text
        self.icon = icon
        self.color = color
    }

    var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon).font(.system(size: 10, weight: .heavy))
            }
            Text(text.uppercased())
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .tracking(1.4)
        }
        .foregroundStyle(color)
    }
}

/// A category's glyph on its own little pastel blob.
struct CategoryBadge: View {
    let category: MemoCategory
    var size: CGFloat = 30
    var filled = true
    /// Shows a tick instead of the category glyph.
    var done = false

    var body: some View {
        ZStack {
            BlobShape(phase: category.blobPhase, amplitude: 0.1)
                .fill(filled ? category.tint : category.tint.opacity(0.16))
            Glyph(done ? .check : category.glyphKind)
                .fill(filled ? Theme.ink : category.tint)
                .frame(width: size * 0.5, height: size * 0.5)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Selectable pill with an icon. Selected fills with the category pastel (or paper).
struct Chip: View {
    let title: String
    var count: Int? = nil
    var glyph: GlyphKind? = nil
    var tint: Color? = nil
    let selected: Bool
    var namespace: Namespace.ID
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let glyph {
                    Glyph(glyph)
                        .fill(selected ? Theme.ink : (tint ?? Theme.paper))
                        .frame(width: 14, height: 14)
                }
                Text(title)
                    .font(Theme.rounded(15, .bold))
                if let count, count > 0 {
                    Text("\(count)")
                        .font(Theme.rounded(13, .semibold))
                        .monospacedDigit()
                        .opacity(0.55)
                        .contentTransition(.numericText())
                }
            }
            .foregroundStyle(selected ? Theme.ink : Theme.paper)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background {
                if selected {
                    Capsule().fill(tint ?? Theme.paper)
                        .matchedGeometryEffect(id: "chip", in: namespace)
                } else {
                    Capsule().fill(Theme.surface)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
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
            ZStack {
                BlobShape(phase: 2.6, amplitude: 0.1)
                    .fill(Theme.danger)
                Image(systemName: Icon.delete)
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(Theme.ink)
            }
            .frame(width: 60, height: 60)
            .padding(.top, 28)

            Text(title)
                .font(Theme.display(26))
                .tracking(-0.6)
                .foregroundStyle(Theme.paper)

            HStack(alignment: .top, spacing: 10) {
                if let category {
                    CategoryBadge(category: category, size: 22)
                }
                Text("\u{201C}\(text)\u{201D}")
                    .font(Theme.rounded(15, .semibold))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.ink))

            Text("you can't get it back.")
                .font(Theme.rounded(13, .semibold))
                .foregroundStyle(Theme.muted)

            Spacer(minLength: 0)

            HStack(spacing: 12) {
                Button { dismiss() } label: {
                    Text("keep it")
                        .font(Theme.rounded(17, .heavy))
                        .foregroundStyle(Theme.paper)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 17)
                        .background(Capsule().fill(Theme.surface))
                }
                .buttonStyle(PressableStyle())

                Button {
                    onConfirm()
                    dismiss()
                } label: {
                    PrimaryPill(title: confirmTitle, systemImage: Icon.delete, fill: Theme.danger)
                }
                .buttonStyle(PressableStyle())
            }
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
        .presentationDetents([.height(430)])
        .presentationBackground(Theme.raised)
        .presentationCornerRadius(36)
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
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

/// Full-width paper pill: the primary action.
struct PrimaryPill: View {
    let title: String
    var systemImage: String? = nil
    /// Black pill for use on a white screen.
    var inverted = false
    /// Overrides the pill color (e.g. red for delete); text stays black.
    var fill: Color? = nil

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
            if let systemImage { Image(systemName: systemImage) }
        }
        .font(Theme.rounded(17, .heavy))
        .foregroundStyle(inverted ? Theme.paper : Theme.ink)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 17)
        .background(Capsule().fill(fill ?? (inverted ? Theme.ink : Theme.paper)))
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
