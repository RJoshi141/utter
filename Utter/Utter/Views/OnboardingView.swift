//
//  OnboardingView.swift
//  Utter
//

import SwiftUI

struct OnboardingView: View {
    var onFinish: () -> Void

    #if DEBUG
    @State private var page = UserDefaults.standard.integer(forKey: "introPage")
    #else
    @State private var page = 0
    #endif
    private let pageCount = 3
    /// The "hold" page flips to white: the same inversion as recording.
    private var inverted: Bool { page == 1 }

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                hello.tag(0)
                hold.tag(1)
                sorted.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(Theme.snappy, value: page)

            HStack(spacing: 6) {
                ForEach(0..<pageCount, id: \.self) { i in
                    Capsule()
                        .fill(i == page ? (inverted ? Theme.ink : Theme.paper)
                                        : (inverted ? Color.black.opacity(0.12) : Theme.surface))
                        .frame(width: i == page ? 22 : 7, height: 7)
                }
            }
            .animation(Theme.bouncy, value: page)
            .padding(.bottom, 24)

            Button {
                if page < pageCount - 1 {
                    withAnimation(Theme.snappy) { page += 1 }
                } else {
                    onFinish()
                }
            } label: {
                PrimaryPill(title: page < pageCount - 1 ? "next" : "start talking",
                            systemImage: page < pageCount - 1 ? "arrow.right" : nil,
                            inverted: inverted)
                    .contentTransition(.interpolate)
            }
            .buttonStyle(PressableStyle())
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            .sensoryFeedback(.selection, trigger: page)
        }
        .background((inverted ? Theme.paper : Theme.ink).ignoresSafeArea())
        .animation(Theme.snappy, value: inverted)
        .preferredColorScheme(inverted ? .light : .dark)
    }

    // MARK: Pages

    private var hello: some View {
        page(
            title: "say it.\nwe'll sort it.",
            body: "voice notes for your wrist and your phone. no typing, no tidying."
        ) {
            VStack(spacing: 28) {
                UtterMark(calm: 0.07)
                    .frame(width: 180, height: 180)
                Wordmark(size: 44)
            }
        }
    }

    private var hold: some View {
        page(
            title: "hold.\ntalk. let go.",
            body: "hold the blob on your watch or phone, say what's on your mind, then let go. that's it.",
            light: true
        ) {
            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let level = CGFloat(max(0, sin(t * 2.3) * 0.5 + sin(t * 5.1) * 0.35))
                ThinkingBlob(level: level, guess: nil, colorAmount: 1)
                    .frame(width: 190, height: 190)
                    .frame(width: 220, height: 240)
            }
        }
    }

    private var sorted: some View {
        page(
            title: "sorted\nfor you.",
            body: "todos, reminders, ideas and notes get filed on their own. change it in a tap."
        ) {
            VStack(spacing: 12) {
                ForEach(Array(MemoCategory.allCases.enumerated()), id: \.element) { i, cat in
                    HStack(spacing: 12) {
                        Glyph(cat.glyphKind)
                            .fill(Theme.ink)
                            .frame(width: 24, height: 24)
                            .frame(width: 34, height: 34)
                        Text(cat.plural)
                            .font(Theme.rounded(20, .heavy))
                            .foregroundStyle(Theme.ink)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(cat.tint))
                    .rotationEffect(.degrees(i.isMultiple(of: 2) ? -2 : 2))
                }
            }
            .frame(width: 260)
        }
    }

    private func page<Art: View>(title: String, body: String, light: Bool = false,
                                 @ViewBuilder art: () -> Art) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 20)
            art()
                .frame(maxWidth: .infinity)
            Spacer(minLength: 20)
            Text(title)
                .font(Theme.display(44))
                .tracking(-1.2)
                .foregroundStyle(light ? Theme.ink : Theme.paper)
                .lineSpacing(-4)
            Text(body)
                .font(Theme.rounded(17, .medium))
                .foregroundStyle(light ? Color.black.opacity(0.55) : Theme.muted)
                .padding(.top, 12)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 28)
    }
}
