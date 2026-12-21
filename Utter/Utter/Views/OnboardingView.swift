//
//  OnboardingView.swift
//  Utter
//
//  Three shots about a voice. Words rise out of a glow, then gather into the
//  orb as you hold and talk; then it settles and the
//  words land as sorted thoughts. Each page moves the same scene along.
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
    /// "hold. talk. let go." sits on white, so the orb's colour is all there is.
    private var light: Bool { page == 1 }

    var body: some View {
        ZStack {
            backdrop
            VoiceScene(page: page)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                TabView(selection: $page) {
                    copy(title: "say it.\nwe'll\nsort it.",
                         body: "voice notes for your wrist and your phone. just say it, no tidying.").tag(0)
                    copy(title: "hold.\ntalk.\nlet go.",
                         body: "hold the orb on your watch or phone and say what's on your mind. let go when you're done.",
                         dark: true).tag(1)
                    copy(title: "sorted\nfor you.",
                         body: "your words become todos, reminders, ideas and notes on their own. change any in a tap.").tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                HStack(spacing: 6) {
                    ForEach(0..<pageCount, id: \.self) { i in
                        Capsule()
                            .fill((light ? Color.black : .white).opacity(i == page ? 1 : 0.25))
                            .frame(width: i == page ? 22 : 7, height: 7)
                    }
                    Spacer()
                }
                .animation(Theme.bouncy, value: page)
                .padding(.horizontal, 28)
                .padding(.bottom, 22)

                Button {
                    if page < pageCount - 1 {
                        withAnimation(Theme.smooth) { page += 1 }
                    } else {
                        onFinish()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text(page < pageCount - 1 ? "next" : "start talking")
                            .contentTransition(.interpolate)
                        Image(systemName: page < pageCount - 1 ? "arrow.right" : "mic.fill")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 17)
                    .glass(.primary, tint: light ? Color.black : nil, in: Capsule())
                    .background(Capsule().fill(.black).opacity(light ? 1 : 0))
                }
                .buttonStyle(PressableStyle())
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
                .sensoryFeedback(.selection, trigger: page)
            }
        }
        .animation(.easeInOut(duration: 0.45), value: light)
        .preferredColorScheme(.dark)
        // The app is dark at its root, so its status bar would be white on white here.
        .statusBarHidden(light)
    }

    private var backdrop: some View {
        ZStack {
            LinearGradient(colors: Theme.night, startPoint: .top, endPoint: .bottom)
            ColorField(style: .first).opacity(page == 0 ? 1 : 0)
            ColorField(style: .last).opacity(page == 2 ? 1 : 0)
            Color.white.opacity(light ? 1 : 0)
        }
        .animation(.easeInOut(duration: 0.5), value: page)
        .ignoresSafeArea()
    }

    private func copy(title: String, body: String, dark: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer()
            Text(title)
                .font(Theme.poster(56))
                .tracking(-2)
                .lineSpacing(-10)
                .foregroundStyle(dark ? Color.black : .white)
                .fixedSize(horizontal: false, vertical: true)
            Text(body)
                .font(.system(size: 17))
                .foregroundStyle((dark ? Color.black : .white).opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 28)
        .padding(.bottom, 24)
    }
}

/// One scene, three positions. The voice is always on screen; what it does
/// changes with the page.
private struct VoiceScene: View {
    let page: Int

    private let said = ["call mom at 6", "oat milk", "what if the app could…", "dentist thursday 3pm",
                        "that song from the café", "book flights", "idea: voice-first notes"]

    private let sorted: [(MemoCategory, String)] = [
        (.reminder, "call mom at 6pm"),
        (.todo, "buy oat milk"),
        (.idea, "voice-first notes app"),
        (.note, "that song from the café"),
    ]

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            Group {
                ZStack {
                    // The aura: big and loose at first, gathered round the orb, then a quiet glow.
                    Aura(level: page == 1 ? 0.25 : 0, blur: 60)
                        .frame(width: w * (page == 0 ? 1.3 : page == 1 ? 0.9 : 0.6),
                               height: w * (page == 0 ? 1.3 : page == 1 ? 0.9 : 0.6))
                        .position(x: w * 0.5, y: h * (page == 2 ? 0.11 : 0.3))
                        .opacity(page == 2 ? 0.7 : page == 1 ? 0 : 1)


                    // Words leaving the voice. Moving on, they're drawn into the
                    // orb's spot and dissolve: the thoughts gather to be said.
                    RisingWords(words: said, color: .white, speed: 1.2)
                        .frame(width: w, height: h * 0.32)
                        .scaleEffect(page == 0 ? 1 : 0.06)
                        .blur(radius: page == 0 ? 0 : 14)
                        .position(x: w / 2, y: h * (page == 0 ? 0.2 : 0.3))
                        .opacity(page == 0 ? 1 : 0)
                        .animation(.spring(response: 0.75, dampingFraction: 0.9), value: page)
                        .animation(.easeIn(duration: page == 0 ? 0.3 : 0.6), value: page == 0)

                    // Hold: the orb blooms out of the gathered glow, just after
                    // the words have gone in.
                    // Sorted: it steps back, small and done, and lets the thoughts out.
                    PretendVoice(active: page == 1) { level, pitch in
                        OrbButton(mode: page == 2 ? .saved : page == 1 ? .recording : .idle, level: level, pitch: pitch, core: 0.36,
                                  shadow: page != 1)
                    }
                        .frame(width: w * 0.42, height: w * 0.42)
                        .scaleEffect(page == 1 ? 1 : page == 2 ? 0.36 : 0.2)
                        .blur(radius: page == 0 ? 18 : 0)
                        .opacity(page == 0 ? 0 : 1)
                        .position(x: w * 0.5, y: h * (page == 2 ? 0.11 : 0.3))
                        .animation(page == 0 ? .easeOut(duration: 0.3)
                                   : .spring(response: page == 2 ? 0.65 : 0.8, dampingFraction: page == 2 ? 0.8 : 0.68)
                                       .delay(page == 1 ? 0.35 : 0), value: page)

                    // Sorted: the words land as thoughts, each in its own colour.
                    // Each thought drops out of the orb as a blurred bead and opens
                    // into a glass card, one after another; going back, they fly home.
                    let stackY = h * 0.36, rowH: CGFloat = 76
                    VStack(spacing: 14) {
                        ForEach(Array(sorted.enumerated()), id: \.offset) { i, item in
                            let home = h * 0.11 - stackY - (CGFloat(i) - 1.5) * rowH
                            ThoughtChip(kind: item.0, text: item.1)
                                .scaleEffect(page == 2 ? 1 : 0.12)
                                .blur(radius: page == 2 ? 0 : 10)
                                .offset(x: page == 2 ? CGFloat([-8, 12, -14, 6][i]) : 0,
                                        y: page == 2 ? 0 : home)
                                                                .opacity(page == 2 ? 1 : 0)
                                .animation(page == 2
                                           ? .spring(response: 0.62, dampingFraction: 0.72).delay(0.25 + 0.11 * Double(i))
                                           : .easeIn(duration: 0.28).delay(0.04 * Double(3 - i)), value: page)
                        }
                    }
                    .frame(width: w * 0.84)
                    .position(x: w * 0.5, y: stackY)
                }
            }
            .animation(.spring(response: 1.0, dampingFraction: 0.82), value: page)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A sorted thought on Liquid Glass, tinted by its kind so the glow behind
/// shows through in that colour.
private struct ThoughtChip: View {
    let kind: MemoCategory
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            KindOrb(kind: kind, size: 30, live: true)
            Text(text)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(kind.label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(kind.gradient[2].opacity(0.55)))
        }
        .padding(.leading, 10)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .glassEffect(.regular.tint(kind.gradient[2].opacity(0.22)), in: .rect(cornerRadius: 24))
        .shadow(color: kind.gradient[2].opacity(0.35), radius: 18, y: 8)
    }
}

private let pretendVoiceEpoch = Date()

/// A pretend voice for the "talk" page, shaped like real speech so the orb
/// reacts the way it will to you: phrases of a second or so made of syllables
/// (about three a second), a quick rise into each word and a slower settle,
/// real gaps between phrases, and a pitch that lifts and falls per phrase.
private struct PretendVoice<Content: View>: View {
    let active: Bool
    @ViewBuilder let content: (_ level: CGFloat, _ pitch: CGFloat) -> Content

    private static func hash(_ n: Double) -> Double {
        let x = sin(n * 12.9898) * 43758.5453
        return x - x.rounded(.down)
    }

    /// Loudness (0...1) and pitch (0...1) at time t.
    static func voice(at t: Double) -> (CGFloat, CGFloat) {
        let cycle = 2.2
        let n = (t / cycle).rounded(.down)
        let u = t - n * cycle                       // time into this cycle
        let length = 0.9 + 0.6 * hash(n)            // phrase length, rest is a gap
        // Syllables: rounded bumps ~3.2/s, each a little louder or softer.
        let sy = u * 3.2
        let k = sy.rounded(.down)
        let bump = pow(max(0, sin(Double.pi * (sy - k))), 0.7) * (0.6 + 0.4 * hash(n * 7 + k))
        // Fast in (80 ms), slow out (~0.3 s) around the phrase.
        let attack = min(1, u / 0.12)
        let release = u <= length ? 1 : exp(-(u - length) / 0.28)
        // Between syllables the level dips but doesn't vanish, as the real mic
        // envelope (fast in, slow out) behaves.
        let level = (0.42 + 0.45 * bump) * attack * release
        // Each phrase sits at its own pitch and lifts or falls through it.
        let pitch = 0.35 + 0.35 * hash(n * 3.1) + 0.15 * sin(u / max(length, 0.1) * Double.pi) * (hash(n) > 0.5 ? 1 : -1)
        return (CGFloat(level), CGFloat(min(1, max(0, pitch))))
    }

    var body: some View {
        TimelineView(.animation(paused: !active)) { context in
            let v = Self.voice(at: context.date.timeIntervalSince(pretendVoiceEpoch))
            content(active ? v.0 : 0, v.1)
        }
    }
}

/// A grainy, abstract field of category colour behind the first and last
/// onboarding pages: a warped colour mesh, so the colours sweep into each
/// other in irregular shapes rather than sitting as round blobs. Deep enough
/// that white type reads on it.
private struct ColorField: View {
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
