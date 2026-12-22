//
//  ThoughtStyles.swift
//  Utter
//
//  How thoughts are ordered, when reminders are due, and the one calm row every
//  thought is drawn with. Identical in both targets — keep in sync.
//  `compact` sizes things for the Watch.
//

import SwiftUI

extension MemoCategory {
    /// Order on screen: what's coming up first, loose thoughts last.
    var rank: Int {
        switch self {
        case .reminder: 0
        case .todo: 1
        case .idea: 2
        case .note: 3
        }
    }

    var sectionTitle: String {
        switch self {
        case .reminder: "coming up"
        case .todo: "to do"
        case .idea: "ideas"
        case .note: "notes"
        }
    }

    static var displayOrder: [MemoCategory] { allCases.sorted { $0.rank < $1.rank } }
}

enum ThoughtOrder {
    /// Open before done; reminders by when they're due, everything else newest first.
    static func sorted(_ memos: [VoiceMemo]) -> [VoiceMemo] {
        memos.sorted { a, b in
            if a.category != b.category { return a.category.rank < b.category.rank }
            if a.isDone != b.isDone { return !a.isDone }
            if a.category == .reminder {
                let da = ReminderDue.due(for: a)?.date ?? .distantFuture
                let db = ReminderDue.due(for: b)?.date ?? .distantFuture
                return da < db
            }
            return a.date > b.date
        }
    }
}

// MARK: - Reminder dates

/// Reads when a reminder is for from its words ("tomorrow at nine", "thursday 3pm").
enum ReminderDue {
    struct Due: Equatable {
        let date: Date
        let hasTime: Bool
    }

    nonisolated(unsafe) private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
    private static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]

    private static let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
    private static let hourWords = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7,
                                    "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "noon": 12]

    /// The day comes from the words, counted from when the thought was said;
    /// the time from the date detector, or a spelled-out hour ("at nine").
    static func due(for memo: VoiceMemo) -> Due? {
        if let picked = memo.due { return Due(date: picked, hasTime: memo.dueHasTime) }
        return parsed(memo)
    }

    /// What the words alone say, ignoring any picked date.
    static func parsed(_ memo: VoiceMemo) -> Due? {
        let text = memo.text.lowercased()
        let cal = Calendar.current
        let said = cal.startOfDay(for: memo.date)
        let words = text.split { !$0.isLetter && !$0.isNumber && $0 != ":" }.map(String.init)

        let match = detector?.firstMatch(in: memo.text, range: NSRange(memo.text.startIndex..., in: memo.text))
        let phrase = match.flatMap { Range($0.range, in: memo.text) }.map { memo.text[$0].lowercased() } ?? ""

        // Time of day.
        var time: (hour: Int, minute: Int)?
        let timeWords = ["at ", ":", "am", "pm", "noon", "o'clock"]
        if let date = match?.date, timeWords.contains(where: { phrase.contains($0) }) {
            let c = cal.dateComponents([.hour, .minute], from: date)
            time = (c.hour ?? 9, c.minute ?? 0)
        } else if let at = words.firstIndex(of: "at"), at + 1 < words.count, var hour = hourWords[words[at + 1]] {
            let rest = words.dropFirst(at + 2).prefix(2)
            if rest.contains("pm") || rest.contains("evening") || rest.contains("night") || (hour <= 6 && !rest.contains("am") && !rest.contains("morning")) {
                if hour < 12 { hour += 12 }
            }
            time = (hour, 0)
        } else if words.contains("tonight") {
            time = (20, 0)
        }

        // Day.
        var day: Date?
        if months.contains(where: { phrase.contains($0) }) || phrase.contains("/"), let date = match?.date {
            day = cal.startOfDay(for: date)
        } else if words.contains("tomorrow") {
            day = cal.date(byAdding: .day, value: 1, to: said)
        } else if words.contains("today") || words.contains("tonight") {
            day = said
        } else if let name = weekdays.firstIndex(where: { words.contains($0) }) {
            let sameDayCounts = !words.contains("next")
            let from = sameDayCounts ? said.addingTimeInterval(-1) : said
            day = cal.nextDate(after: from, matching: DateComponents(weekday: name + 1), matchingPolicy: .nextTime)
        } else if let time {
            // Just a time: the next one after it was said.
            let candidate = cal.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: memo.date) ?? memo.date
            day = cal.startOfDay(for: candidate < memo.date ? candidate.addingTimeInterval(86_400) : candidate)
        }

        guard let day else { return nil }
        guard let time else { return Due(date: day, hasTime: false) }
        let date = cal.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: day) ?? day
        return Due(date: date, hasTime: true)
    }

    static func label(for memo: VoiceMemo) -> String {
        guard let due = due(for: memo) else { return "no date yet" }
        let cal = Calendar.current
        let day: String
        if cal.isDateInToday(due.date) { day = "today" }
        else if cal.isDateInTomorrow(due.date) { day = "tomorrow" }
        else if cal.isDateInYesterday(due.date) { day = "yesterday" }
        else { day = due.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()).lowercased() }
        guard due.hasTime else { return day }
        return "\(day) · \(due.date.formatted(date: .omitted, time: .shortened).lowercased())"
    }
}

// MARK: - Small pieces

/// A date on a little card: the month in the reminder's coral, the day big.
struct CalendarTile: View {
    /// nil shows a "someday" card.
    let date: Date?
    var tint: Color = MemoCategory.reminder.gradient[2]
    var size: CGFloat = 56

    var body: some View {
        VStack(spacing: size * 0.02) {
            Text(date?.formatted(.dateTime.month(.abbreviated)).lowercased() ?? "soon")
                .font(.system(size: size * 0.18, weight: .medium))
                .foregroundStyle(tint)
            if let date {
                Text(date.formatted(.dateTime.day()))
                    .font(.system(size: size * 0.4, weight: .medium))
                    .foregroundStyle(Theme.fg)
                    .monospacedDigit()
                Text(date.formatted(.dateTime.weekday(.abbreviated)).lowercased())
                    .font(.system(size: size * 0.15))
                    .foregroundStyle(Theme.text2)
            } else {
                Image(systemName: "bell")
                    .font(.system(size: size * 0.3))
                    .foregroundStyle(Theme.fg)
                    .padding(.vertical, size * 0.04)
            }
        }
        .frame(width: size, height: size * 1.1)
        .card(radius: size * 0.26)
        .accessibilityHidden(true)
    }
}

/// A round checkbox: a hairline ring, filled solid with a tick when done.
struct Checkbox: View {
    let done: Bool
    var size: CGFloat = 24
    /// The card colour it sits on, if any: then it draws in white, ticked in that colour.
    var onColor: Color? = nil

    var body: some View {
        ZStack {
            Circle().strokeBorder(onColor == nil ? Theme.text3 : .white.opacity(0.8), lineWidth: 1.5).opacity(done ? 0 : 1)
            Circle().fill(onColor == nil ? Theme.fg : .white).scaleEffect(done ? 1 : 0.4).opacity(done ? 1 : 0)
            Image(systemName: "checkmark")
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(onColor ?? Theme.bg)
                .scaleEffect(done ? 1 : 0.3)
                .opacity(done ? 1 : 0)
        }
        .frame(width: size, height: size)
        .animation(Theme.bouncy, value: done)
    }
}

/// The kind's name on a solid tinted pill, as on the onboarding glass.
struct KindTag: View {
    let kind: MemoCategory
    var compact = false

    var body: some View {
        Text(kind.label)
            .font(.system(size: compact ? 10 : 12, weight: .medium))
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, compact ? 7 : 9)
            .padding(.vertical, compact ? 2.5 : 4)
            .background(Capsule().fill(kind.gradient[2].opacity(Theme.isLight ? 0.9 : 0.55)))
    }
}

/// A due time as a quiet pill.
struct DuePill: View {
    let text: String
    var compact = false
    /// On a coloured card: white text on a light white wash.
    var onColor = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "bell")
            Text(text).lineLimit(1)
        }
        .font(.system(size: compact ? 10 : 12, weight: .medium))
        .foregroundStyle(onColor ? .white.opacity(0.92) : Theme.text2)
        .padding(.horizontal, compact ? 7 : 9)
        .padding(.vertical, compact ? 3 : 5)
        .background(Capsule().fill(onColor ? .white.opacity(0.2) : Theme.sunken))
    }
}

// MARK: - The thought row

/// Every thought, every kind: a pill of glass tinted by its kind, with its orb
/// (or a checkbox for todos), the words, and a line with its kind tag and detail.
struct ThoughtRow<Accessory: View>: View {
    let memo: VoiceMemo
    var compact = false
    var onToggle: (() -> Void)? = nil
    @ViewBuilder var accessory: () -> Accessory

    private var lead: CGFloat { compact ? 18 : 26 }

    /// On iPhone the card is filled with the kind's colour, so its text is white;
    /// on the Watch the card is tinted glass on black and uses the usual inks.
    private var ink: Color { Theme.solidThoughts ? .white : Theme.fg }
    private var ink3: Color { Theme.solidThoughts ? .white.opacity(0.62) : Theme.text3 }

    var body: some View {
        HStack(alignment: .top, spacing: compact ? 9 : 14) {
            leading
                .padding(.top, compact ? 1 : 0)

            VStack(alignment: .leading, spacing: compact ? 4 : 6) {
                Text(memo.text)
                    .font(compact ? .system(size: 15) : Theme.body)
                    .foregroundStyle(memo.isDone ? ink3 : ink)
                    .strikethrough(memo.isDone, color: ink3)
                    .lineLimit(compact ? 3 : 4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                meta
            }

            accessory()
        }
        .padding(.horizontal, compact ? 10 : 14)
        .padding(.vertical, compact ? 10 : 13)
        .thoughtSurface(memo.category, radius: compact ? 20 : 24, glow: !compact && !memo.isDone)
        .opacity(memo.isDone ? 0.7 : 1)
        .animation(Theme.bouncy, value: memo.isDone)
    }

    @ViewBuilder
    private var leading: some View {
        if memo.category == .todo {
            if let onToggle {
                Button(action: onToggle) {
                    Checkbox(done: memo.isDone, size: lead, onColor: Theme.solidThoughts ? memo.category.gradient[2] : nil)
                        .padding(8)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .padding(-8)
                .accessibilityLabel(memo.isDone ? "Mark not done" : "Mark done")
            } else {
                Checkbox(done: memo.isDone, size: lead, onColor: Theme.solidThoughts ? memo.category.gradient[2] : nil)
            }
        } else if !Theme.solidThoughts {
            // On iPhone the card's colour says the kind, so no orb.
            KindOrb(kind: memo.category, size: lead)
                .overlay {
                    if memo.isDone {
                        Image(systemName: "checkmark")
                            .font(.system(size: lead * 0.45, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                .opacity(memo.isDone ? 0.5 : 1)
        }
    }

    @ViewBuilder
    private var meta: some View {
        HStack(spacing: 6) {
            // On iPhone the card's colour says the kind, so no tag.
            if !Theme.solidThoughts { KindTag(kind: memo.category, compact: compact) }
            if memo.category == .reminder {
                DuePill(text: ReminderDue.label(for: memo), compact: compact, onColor: Theme.solidThoughts)
            } else if !compact {
                Text(memo.date.formatted(date: .omitted, time: .shortened).lowercased())
                    .font(Theme.caption)
                    .foregroundStyle(ink3)
            }
        }
    }
}

extension ThoughtRow where Accessory == EmptyView {
    init(memo: VoiceMemo, compact: Bool = false, onToggle: (() -> Void)? = nil) {
        self.init(memo: memo, compact: compact, onToggle: onToggle) { EmptyView() }
    }
}

// MARK: - Celebration

/// A soft, one-shot rise of little kind-coloured orbs. Bump `trigger` to fire it.
struct ConfettiBurst: View {
    let trigger: Int
    var count = 36

    @State private var start: Date?

    private struct Piece {
        let x: Double, drift: Double, speed: Double, size: Double, colors: [Color], delay: Double
    }

    @State private var pieces: [Piece] = []
    private let duration = 2.2

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { context in
            Canvas { ctx, size in
                guard let start else { return }
                let t = context.date.timeIntervalSince(start)
                for p in pieces {
                    let life = t - p.delay
                    guard life > 0, life < duration else { continue }
                    let k = life / duration
                    // Float up from the bottom, slowing as they go.
                    let y = size.height * (1.02 - p.speed * (1 - pow(1 - k, 2.2)))
                    let x = p.x * size.width + sin(life * 2 + p.drift * 6) * 14 + p.drift * 30 * k
                    let r = p.size * (0.6 + 0.4 * sin(.pi * min(1, k * 1.6)))
                    var piece = ctx
                    piece.opacity = min(1, k * 6) * (1 - k)
                    let rect = CGRect(x: x - r / 2, y: y - r / 2, width: r, height: r)
                    piece.fill(
                        Path(ellipseIn: rect),
                        with: .radialGradient(Gradient(colors: p.colors), center: CGPoint(x: rect.minX + r * 0.32, y: rect.minY + r * 0.28), startRadius: 0, endRadius: r)
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { _, _ in fire() }
    }

    private func fire() {
        let palettes = MemoCategory.allCases.map(\.gradient) + [Theme.brand]
        pieces = (0..<count).map { _ in
            Piece(
                x: .random(in: 0.05...0.95),
                drift: .random(in: -1...1),
                speed: .random(in: 0.35...0.85),
                size: .random(in: 10...26),
                colors: palettes.randomElement()!,
                delay: .random(in: 0...0.4)
            )
        }
        start = .now
        let current = start
        Task {
            try? await Task.sleep(for: .seconds(duration + 0.6))
            if start == current { start = nil }
        }
    }
}
