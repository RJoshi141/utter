//
//  ThoughtStyles.swift
//  Utter
//
//  Every category has its own look: todos are a paper checklist, reminders are
//  tear-off calendar pages, ideas are scribbled sticky notes, notes are typed.
//  Mirrored from the iPhone target (Utter/DesignSystem/ThoughtStyles.swift) — keep in sync.
//

import SwiftUI
import CoreText

// MARK: - Fonts & paper

enum UtterFonts {
    /// Caveat (SIL OFL, bundled) is the scribble hand for ideas.
    static func register() {
        guard let url = Bundle.main.url(forResource: "Caveat", withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
}

extension Theme {
    static func scribble(_ size: CGFloat) -> Font { .custom("Caveat-Regular", size: size).weight(.bold) }
    static func typewriter(_ size: CGFloat) -> Font { .custom("CourierNewPS-BoldMT", size: size) }

    static let sheet = Color(hex: "F7F3E8")
    static let sheetRule = Color(hex: "D3E0EC")
    static let sheetMargin = Color(hex: "EBA9A5")
    static let sheetInk = Color(hex: "1C1C1C")
}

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

// MARK: - Reminder: a tear-off calendar page

struct CalendarTile: View {
    /// nil shows a "someday" page.
    let date: Date?
    var tint: Color = MemoCategory.reminder.tint
    var size: CGFloat = 56

    var body: some View {
        VStack(spacing: 0) {
            Text(date?.formatted(.dateTime.month(.abbreviated)).uppercased() ?? "SOON")
                .font(Theme.rounded(size * 0.2, .black))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, size * 0.05)
                .background(tint)
            VStack(spacing: -size * 0.04) {
                if let date {
                    Text(date.formatted(.dateTime.day()))
                        .font(Theme.rounded(size * 0.42, .black))
                    Text(date.formatted(.dateTime.weekday(.abbreviated)).lowercased())
                        .font(Theme.rounded(size * 0.16, .heavy))
                        .opacity(0.45)
                } else {
                    Glyph(.reminder)
                        .frame(width: size * 0.36, height: size * 0.36)
                    Text("someday")
                        .font(Theme.rounded(size * 0.15, .heavy))
                        .opacity(0.45)
                        .padding(.top, size * 0.06)
                }
            }
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.sheet)
        }
        .frame(width: size, height: size * 1.1)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.2, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct ReminderCard<Accessory: View>: View {
    let memo: VoiceMemo
    var compact = false
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        let tint = memo.category.tint
        HStack(spacing: compact ? 9 : 14) {
            CalendarTile(date: ReminderDue.due(for: memo)?.date, size: compact ? 38 : 56)
                .opacity(memo.isDone ? 0.35 : 1)
                .overlay {
                    if memo.isDone {
                        Glyph(.check).fill(Theme.paper).frame(width: compact ? 16 : 22, height: compact ? 16 : 22)
                    }
                }

            VStack(alignment: .leading, spacing: compact ? 3 : 5) {
                Text(memo.text)
                    .font(compact ? Theme.rounded(14, .bold) : .system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.paper.opacity(memo.isDone ? 0.4 : 1))
                    .strikethrough(memo.isDone, color: Theme.paper.opacity(0.4))
                    .lineLimit(compact ? 3 : 4)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 4) {
                    Glyph(.reminder).fill(tint).frame(width: compact ? 9 : 12, height: compact ? 9 : 12)
                    Text(ReminderDue.label(for: memo))
                        .lineLimit(1)
                }
                .font(Theme.rounded(compact ? 10 : 12, .bold))
                .foregroundStyle(tint.opacity(memo.isDone ? 0.5 : 1))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            accessory()
        }
        .padding(compact ? 8 : 12)
        .background(
            RoundedRectangle(cornerRadius: compact ? 16 : 22, style: .continuous)
                .fill(Theme.surface)
        )
    }
}

extension ReminderCard where Accessory == EmptyView {
    init(memo: VoiceMemo, compact: Bool = false) {
        self.init(memo: memo, compact: compact) { EmptyView() }
    }
}

// MARK: - Todo: a line on a paper checklist

/// Where a row sits on the sheet, so stacked rows read as one piece of paper.
enum SheetPosition { case top, middle, bottom, single }

struct PaperSheet: View {
    var position: SheetPosition = .single
    var radius: CGFloat = 20
    var margin: CGFloat = 50
    var ruled = true

    var body: some View {
        let top: CGFloat = position == .top || position == .single ? radius : 0
        let bottom: CGFloat = position == .bottom || position == .single ? radius : 0
        let shape = UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
        shape
            .fill(Theme.sheet)
            .overlay(alignment: .leading) {
                Rectangle().fill(Theme.sheetMargin).frame(width: 1.5).padding(.leading, margin)
            }
            .overlay(alignment: .bottom) {
                if ruled && position != .bottom && position != .single {
                    Rectangle().fill(Theme.sheetRule).frame(height: 1.5)
                }
            }
            .clipShape(shape)
    }
}

/// A pen-drawn box; ticks green with a black check.
struct PaperCheckbox: View {
    let done: Bool
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(done ? MemoCategory.todo.tint : .clear)
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .strokeBorder(Theme.sheetInk, lineWidth: size * 0.1)
            if done {
                Glyph(.check)
                    .fill(Theme.sheetInk)
                    .frame(width: size * 0.62, height: size * 0.62)
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            }
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(-3))
    }
}

struct TodoLine: View {
    let memo: VoiceMemo
    var compact = false
    var margin: CGFloat = 50
    var onToggle: (() -> Void)?

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if let onToggle {
                    Button(action: onToggle) {
                        PaperCheckbox(done: memo.isDone, size: compact ? 16 : 22)
                            .frame(width: margin, height: 40)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                        .accessibilityLabel(memo.isDone ? "Mark not done" : "Mark done")
                } else {
                    PaperCheckbox(done: memo.isDone, size: compact ? 16 : 22)
                }
            }
            .frame(width: margin)

            Text(memo.text)
                .font(compact ? Theme.rounded(14, .bold) : .system(size: 17, weight: .medium))
                .foregroundStyle(Theme.sheetInk.opacity(memo.isDone ? 0.35 : 1))
                .strikethrough(memo.isDone, color: Theme.sheetInk.opacity(0.55))
                .lineLimit(compact ? 3 : 4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, compact ? 7 : 12)

            if !compact {
                Text(memo.date.formatted(date: .omitted, time: .shortened).lowercased())
                    .font(Theme.rounded(11, .bold))
                    .foregroundStyle(Theme.sheetInk.opacity(0.3))
                    .padding(.leading, 8)
            }
        }
        .padding(.vertical, compact ? 9 : 14)
        .padding(.trailing, compact ? 10 : 16)
        .animation(Theme.bouncy, value: memo.isDone)
    }
}

/// The top of the checklist sheet.
struct TodoSheetHeader: View {
    let open: Int
    let total: Int
    var margin: CGFloat = 50
    var compact = false

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("to do.")
                .font(Theme.scribble(compact ? 22 : 30))
            Spacer()
            Text(open == 0 ? "all done!" : "\(open) left")
                .font(Theme.rounded(compact ? 11 : 13, .heavy))
                .opacity(0.45)
                .contentTransition(.numericText())
        }
        .foregroundStyle(Theme.sheetInk)
        .padding(.leading, margin + (compact ? 7 : 12))
        .padding(.trailing, compact ? 10 : 16)
        .padding(.top, compact ? 8 : 12)
        .padding(.bottom, compact ? 2 : 6)
    }
}

// MARK: - Idea: a scribbled sticky note

struct IdeaNote: View {
    let memo: VoiceMemo
    var compact = false

    /// A steady, per-thought tilt so the pile looks hand-placed.
    private var tilt: Double {
        let b = memo.id.uuid
        return (Double(b.0 % 5) - 2) * (compact ? 0.6 : 0.9)
    }

    var body: some View {
        let tint = memo.category.tint
        VStack(alignment: .leading, spacing: compact ? 2 : 4) {
            HStack(alignment: .top) {
                Glyph(memo.isDone ? .check : .idea)
                    .fill(Theme.ink)
                    .frame(width: compact ? 13 : 18, height: compact ? 13 : 18)
                Spacer()
                Text(memo.date.formatted(date: .omitted, time: .shortened).lowercased())
                    .font(Theme.scribble(compact ? 14 : 17))
                    .foregroundStyle(Theme.ink.opacity(0.5))
            }
            Text(memo.text)
                .font(Theme.scribble(compact ? 21 : 27))
                .foregroundStyle(Theme.ink.opacity(memo.isDone ? 0.4 : 0.9))
                .strikethrough(memo.isDone, color: Theme.ink.opacity(0.6))
                .lineSpacing(compact ? -3 : -4)
                .lineLimit(compact ? 4 : 6)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, compact ? 10 : 16)
        .padding(.top, compact ? 10 : 14)
        .padding(.bottom, compact ? 8 : 14)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 4, bottomTrailingRadius: compact ? 16 : 24, topTrailingRadius: 4, style: .continuous)
                .fill(tint.opacity(memo.isDone ? 0.45 : 1))
                .shadow(color: .black.opacity(0.35), radius: 6, y: 4)
        )
        .overlay(alignment: .top) {
            // A strip of tape holding it up.
            Rectangle()
                .fill(Color.white.opacity(0.4))
                .frame(width: compact ? 30 : 48, height: compact ? 10 : 15)
                .rotationEffect(.degrees(-tilt * 2 - 3))
                .offset(y: compact ? -5 : -7)
        }
        .rotationEffect(.degrees(tilt))
    }
}

// MARK: - Note: typed out

struct NoteCard: View {
    let memo: VoiceMemo
    var compact = false

    var body: some View {
        let tint = memo.category.tint
        VStack(alignment: .leading, spacing: compact ? 4 : 8) {
            Text("\u{201C}")
                .font(.system(size: compact ? 30 : 46, weight: .black, design: .serif))
                .foregroundStyle(tint)
                .frame(height: compact ? 14 : 22, alignment: .top)
                .accessibilityHidden(true)
            Text(memo.text)
                .font(Theme.typewriter(compact ? 13 : 16))
                .foregroundStyle(Theme.paper.opacity(memo.isDone ? 0.4 : 0.92))
                .strikethrough(memo.isDone, color: Theme.paper.opacity(0.4))
                .lineSpacing(compact ? 1 : 3)
                .lineLimit(compact ? 4 : 6)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 4) {
                Glyph(memo.isDone ? .check : .note).fill(tint).frame(width: compact ? 9 : 12, height: compact ? 9 : 12)
                Text(memo.date.formatted(date: .omitted, time: .shortened).lowercased())
            }
            .font(Theme.rounded(compact ? 10 : 12, .bold))
            .foregroundStyle(tint.opacity(0.8))
        }
        .padding(.horizontal, compact ? 10 : 18)
        .padding(.top, compact ? 8 : 14)
        .padding(.bottom, compact ? 9 : 16)
        .background(
            RoundedRectangle(cornerRadius: compact ? 14 : 20, style: .continuous)
                .fill(tint.opacity(0.11))
        )
    }
}

// MARK: - Confetti

/// A one-shot burst in the category colors. Bump `trigger` to fire it.
struct ConfettiBurst: View {
    let trigger: Int
    var count = 70

    @State private var start: Date?

    private struct Piece {
        let x: Double, drift: Double, speed: Double, spin: Double, size: Double, color: Color, round: Bool, delay: Double
    }

    @State private var pieces: [Piece] = []
    private let duration = 2.6

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { context in
            Canvas { ctx, size in
                guard let start else { return }
                let t = context.date.timeIntervalSince(start)
                for p in pieces {
                    let life = t - p.delay
                    guard life > 0 else { continue }
                    let y = -20 + p.speed * life * size.height * 0.45 + 0.5 * 900 * life * life * 0.35
                    guard y < size.height + 30 else { continue }
                    let x = p.x * size.width + sin(life * 3 + p.drift * 6) * 26 + p.drift * 60 * life
                    var piece = ctx
                    piece.opacity = max(0, min(1, (duration - life) * 1.5))
                    piece.translateBy(x: x, y: y)
                    piece.rotate(by: .radians(p.spin * life))
                    let rect = CGRect(x: -p.size / 2, y: -p.size / 4, width: p.size, height: p.round ? p.size : p.size / 2)
                    let path = p.round ? Path(ellipseIn: rect) : Path(roundedRect: rect, cornerRadius: 1.5)
                    piece.fill(path, with: .color(p.color))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { _, _ in fire() }
    }

    private func fire() {
        let colors = MemoCategory.allCases.map(\.tint) + [Theme.paper]
        pieces = (0..<count).map { _ in
            Piece(
                x: .random(in: 0...1),
                drift: .random(in: -1...1),
                speed: .random(in: 0.2...0.9),
                spin: .random(in: -8...8),
                size: .random(in: 6...12),
                color: colors.randomElement()!,
                round: Bool.random() && Bool.random(),
                delay: .random(in: 0...0.35)
            )
        }
        start = .now
        let current = start
        Task {
            try? await Task.sleep(for: .seconds(duration + 0.5))
            if start == current { start = nil }
        }
    }
}
