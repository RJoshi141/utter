//
//  WatchScreens.swift
//  UtterWatch Watch App
//
//  The pages below the blob: today's list, memo detail, and your week.
//

import SwiftUI
import WatchKit

// MARK: - Shared bits

/// A category's glyph on its own little pastel blob.
struct WatchBadge: View {
    let category: MemoCategory
    var size: CGFloat = 26
    var filled = true
    /// Shows a tick instead of the category glyph.
    var done = false

    var body: some View {
        ZStack {
            BlobShape(phase: category.blobPhase, amplitude: 0.1)
                .fill(filled ? category.tint : category.tint.opacity(0.18))
            Glyph(done ? .check : category.glyphKind)
                .fill(filled ? Theme.ink : category.tint)
                .frame(width: size * 0.5, height: size * 0.5)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Full-screen "are you sure?" before a thought is thrown away.
struct WatchConfirmDelete: View {
    var title = "delete this thought?"
    let text: String
    var category: MemoCategory? = nil
    var confirmTitle = "delete"
    let onConfirm: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                ZStack {
                    BlobShape(phase: 2.6, amplitude: 0.1).fill(Theme.danger)
                    Image(systemName: Icon.delete)
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                }
                .frame(width: 46, height: 46)

                Text(title)
                    .font(Theme.display(18))
                    .tracking(-0.4)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.paper)

                HStack(alignment: .top, spacing: 6) {
                    if let category { WatchBadge(category: category, size: 16) }
                    Text("\u{201C}\(text)\u{201D}")
                        .font(Theme.rounded(12, .semibold))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(3)
                }

                Button {
                    WatchSounds.play(.toss)
                    onConfirm()
                    dismiss()
                } label: {
                    Label(confirmTitle, systemImage: Icon.delete)
                        .font(Theme.rounded(15, .heavy))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Theme.danger))
                }
                .buttonStyle(.plain)
                .padding(.top, 4)

                Button { dismiss() } label: {
                    Text("keep it")
                        .font(Theme.rounded(15, .heavy))
                        .foregroundStyle(Theme.paper)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Theme.surface))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)
        }
        .onAppear { WatchSounds.play(.ask) }
    }
}

private struct PageTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(Theme.display(22))
            .tracking(-0.5)
            .foregroundStyle(Theme.paper)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Today

struct TodayScreen: View {
    @EnvironmentObject private var sync: WatchConnectivityManager
    @State private var pendingDelete: VoiceMemo?
    @State private var confetti = 0
    @State private var previewDue: VoiceMemo?

    private var todays: [VoiceMemo] {
        #if DEBUG
        if let only = UserDefaults.standard.string(forKey: "todayOnly").flatMap(MemoCategory.init(rawValue:)) {
            return sync.memos.filter { $0.category == only }
        }
        if UserDefaults.standard.bool(forKey: "todayShowsAll") { return sync.memos }
        #endif
        return sync.memos.filter { Calendar.current.isDateInToday($0.date) }
    }

    /// Falls back to recent memos so the page is never empty when history exists.
    /// Grouped by category, each in its own style.
    private var shown: (title: String, memos: [VoiceMemo]) {
        if !todays.isEmpty { return ("today.", ThoughtOrder.sorted(todays)) }
        let recent = sync.memos.sorted { $0.date > $1.date }.prefix(8)
        return ("recent.", ThoughtOrder.sorted(Array(recent)))
    }

    private func toggle(_ memo: VoiceMemo) {
        let finishesTodos = memo.category == .todo && !memo.isDone
            && sync.memos.filter { $0.category == .todo && !$0.isDone }.count == 1
        withAnimation(Theme.snappy) { sync.perform(.setDone(memo.id, !memo.isDone)) }
        WatchSounds.play(memo.isDone ? .tap : .done)
        if finishesTodos { confetti += 1 }
    }

    var body: some View {
        let shown = shown
        List {
            VStack(alignment: .leading, spacing: 2) {
                PageTitle(text: shown.title)
                let open = shown.memos.filter { !$0.isDone }.count
                Text(shown.memos.isEmpty ? "nothing yet" : "\(open) open · \(shown.memos.count - open) done")
                    .font(Theme.rounded(12, .semibold))
                    .foregroundStyle(Theme.muted)
                    .contentTransition(.numericText())
            }
            .listRowBackground(Color.clear)

            if sync.outboxCount > 0 {
                Label("\(sync.outboxCount) on the way to your phone", systemImage: "paperplane.fill")
                    .font(Theme.rounded(12, .semibold))
                    .foregroundStyle(Theme.muted)
                    .listRowBackground(Color.clear)
            }

            if shown.memos.isEmpty {
                VStack(spacing: 8) {
                    UtterMark(calm: 0.02, blob: Theme.surface)
                        .frame(width: 44, height: 44)
                    Text("swipe up and say something.")
                        .font(Theme.rounded(13, .semibold))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
            }

            ForEach(Array(shown.memos.enumerated()), id: \.element.id) { index, memo in
                let startsGroup = index == 0 || shown.memos[index - 1].category != memo.category
                if startsGroup {
                    HStack(spacing: 4) {
                        Glyph(memo.category.glyphKind).fill(memo.category.tint).frame(width: 10, height: 10)
                        Text(memo.category.sectionTitle)
                    }
                    .font(Theme.rounded(11, .heavy))
                    .foregroundStyle(Theme.muted)
                    .textCase(.uppercase)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 6, bottom: 0, trailing: 2))
                }
                NavigationLink(value: memo.id) {
                    WatchThought(memo: memo)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 3, leading: 2, bottom: 3, trailing: 2))
                .swipeActions(edge: .leading) {
                    // Only todos get ticked off.
                    if memo.category == .todo {
                    Button {
                        toggle(memo)
                    } label: {
                        // watchOS repaints swipe icons white; a pre-colored
                        // image keeps it black on the white button.
                        Image(uiImage: Self.blackSymbol(memo.isDone ? "arrow.uturn.backward" : "checkmark"))
                    }
                    // Undo is black on white; marking done is black on white too,
                    // so it reads against the colored card.
                    .tint(Theme.paper)
                    }
                }
                .swipeActions(edge: .trailing) {
                    Button {
                        pendingDelete = memo
                    } label: {
                        Image(systemName: Icon.delete)
                    }
                    .tint(Theme.danger)
                }
            }
        }
        .listStyle(.carousel)
        .animation(Theme.snappy, value: sync.memos)
        .overlay { ConfettiBurst(trigger: confetti, count: 40).ignoresSafeArea() }
        #if DEBUG
        .sheet(item: $previewDue) { memo in WatchDueSheet(memo: memo) { _, _, _ in } }
        .onAppear {
            if UserDefaults.standard.bool(forKey: "previewDue") {
                previewDue = sync.memos.first { $0.category == .reminder }
            }
        }
        #endif
        .sheet(item: $pendingDelete) { memo in
            WatchConfirmDelete(text: memo.text, category: memo.category) {
                withAnimation(Theme.snappy) { sync.perform(.delete(memo.id)) }
            }
        }
    }
}

extension TodayScreen {
    static func blackSymbol(_ name: String) -> UIImage {
        let config = UIImage.SymbolConfiguration(pointSize: 20, weight: .heavy)
        return (UIImage(systemName: name, withConfiguration: config) ?? UIImage())
            .withTintColor(.black, renderingMode: .alwaysOriginal)
    }
}

/// One thought on Today, in its category's style. Each row stands alone: the
/// carousel list scales rows as they scroll, so nothing may span two rows.
struct WatchThought: View {
    let memo: VoiceMemo

    var body: some View {
        Group {
            switch memo.category {
            case .todo:
                TodoLine(memo: memo, compact: true, margin: 30)
                    .background(PaperSheet(position: .single, radius: 14, margin: 30))
            case .reminder:
                ReminderCard(memo: memo, compact: true)
            case .idea:
                IdeaNote(memo: memo, compact: true)
                    .padding(.vertical, 5)
                    .padding(.horizontal, 3)
            case .note:
                NoteCard(memo: memo, compact: true)
            }
        }
        .animation(Theme.snappy, value: memo.isDone)
    }
}

// MARK: - Reminder date

/// "when?": a calendar page you flip through day by day, then a time chip.
struct WatchDueSheet: View {
    let memo: VoiceMemo
    var onSet: (Date?, Bool, Int?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var day: Date
    /// nil is "any time" (an all-day reminder).
    @State private var hour: Int?
    @State private var minute: Int
    /// Stepping to an exact time instead of a preset.
    @State private var custom: Bool
    /// Minutes before; nil is no alert.
    @State private var alert: Int?

    private let cal = Calendar.current
    private let tint = MemoCategory.reminder.tint
    private let presets = [9, 12, 15, 18, 20]

    init(memo: VoiceMemo, onSet: @escaping (Date?, Bool, Int?) -> Void) {
        self.memo = memo
        self.onSet = onSet
        let cal = Calendar.current
        _alert = State(initialValue: memo.due == nil ? 10 : memo.alert)
        if let due = ReminderDue.due(for: memo) {
            _day = State(initialValue: cal.startOfDay(for: due.date))
            let c = cal.dateComponents([.hour, .minute], from: due.date)
            _hour = State(initialValue: due.hasTime ? c.hour : nil)
            _minute = State(initialValue: due.hasTime ? (c.minute ?? 0) : 0)
            _custom = State(initialValue: due.hasTime && ((c.minute ?? 0) != 0 || ![9, 12, 15, 18, 20].contains(c.hour ?? 9)))
        } else {
            _day = State(initialValue: cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: .now)) ?? .now)
            _hour = State(initialValue: 9)
            _minute = State(initialValue: 0)
            _custom = State(initialValue: false)
        }
    }

    private var dayName: String {
        if cal.isDateInToday(day) { return "today" }
        if cal.isDateInTomorrow(day) { return "tomorrow" }
        return day.formatted(.dateTime.weekday(.wide)).lowercased()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                HStack(spacing: 4) {
                    Glyph(.reminder).fill(tint).frame(width: 13, height: 13)
                    Text("when?")
                        .font(Theme.display(19))
                        .foregroundStyle(Theme.paper)
                    Spacer()
                }

                // The page, with a flip either side.
                HStack(spacing: 6) {
                    flip("chevron.left", by: -1)
                        .disabled(cal.isDateInToday(day))
                        .opacity(cal.isDateInToday(day) ? 0.3 : 1)
                    VStack(spacing: 4) {
                        CalendarTile(date: day, size: 54)
                            .id(day)
                            .transition(.asymmetric(insertion: .scale(scale: 0.85).combined(with: .opacity), removal: .opacity))
                        Text(dayName)
                            .font(Theme.rounded(12, .heavy))
                            .foregroundStyle(tint)
                    }
                    .frame(maxWidth: .infinity)
                    flip("chevron.right", by: 1)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 3), spacing: 5) {
                    timeChip("any time", selected: hour == nil) { hour = nil; custom = false }
                    ForEach(presets, id: \.self) { preset in
                        timeChip(presetLabel(preset), selected: !custom && hour == preset && minute == 0) {
                            hour = preset
                            minute = 0
                            custom = false
                        }
                    }
                }
                timeChip(custom ? "exact time" : "other time…", selected: custom) {
                    if hour == nil { hour = 9 }
                    custom = true
                }

                if custom, let hour {
                    // Step to any time, 15 minutes a tap.
                    HStack(spacing: 6) {
                        stepper("minus", by: -15)
                        Text(timeText(hour: hour, minute: minute))
                            .font(Theme.rounded(20, .black))
                            .foregroundStyle(Theme.paper)
                            .contentTransition(.numericText())
                            .frame(maxWidth: .infinity)
                        stepper("plus", by: 15)
                    }
                    .transition(.opacity)
                }

                Group {
                    HStack(spacing: 4) {
                        Image(systemName: "bell.fill").font(.system(size: 9, weight: .bold))
                        Text("ALERT")
                    }
                    .font(Theme.rounded(10, .bold))
                    .tracking(1)
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 2), spacing: 5) {
                        ForEach([(String, Int?)](arrayLiteral: ("none", nil), ("at time", 0), ("10 min", 10), ("1 hr", 60)), id: \.0) { option in
                            timeChip(option.0, selected: alert == option.1) { alert = option.1 }
                        }
                    }
                }

                Button {
                    if let hour {
                        onSet(cal.date(bySettingHour: hour, minute: minute, second: 0, of: day), true, alert)
                    } else {
                        onSet(day, false, alert)
                    }
                    dismiss()
                } label: {
                    Text("set")
                        .font(Theme.rounded(15, .heavy))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(tint))
                }
                .buttonStyle(.plain)
                .padding(.top, 2)

                Button {
                    onSet(nil, true, nil)
                    dismiss()
                } label: {
                    Text("no date")
                        .font(Theme.rounded(13, .bold))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func presetLabel(_ hour: Int) -> String {
        hour == 12 ? "noon" : timeText(hour: hour, minute: 0)
    }

    private func timeText(hour: Int, minute: Int) -> String {
        let date = cal.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        return minute == 0
            ? date.formatted(.dateTime.hour()).lowercased().replacingOccurrences(of: " ", with: "")
            : date.formatted(date: .omitted, time: .shortened).lowercased()
    }

    private func timeChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(Theme.snappy) { action() }
            WatchSounds.play(.tap)
        } label: {
            Text(title)
                .font(Theme.rounded(13, .heavy))
                .foregroundStyle(selected ? Theme.ink : Theme.paper)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Capsule().fill(selected ? tint : Theme.surface))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func stepper(_ icon: String, by minutes: Int) -> some View {
        Button {
            guard let current = hour else { return }
            let total = ((current * 60 + minute + minutes) % 1440 + 1440) % 1440
            withAnimation(Theme.snappy) {
                hour = total / 60
                minute = total % 60
            }
            WatchSounds.play(.tap)
        } label: {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(Theme.ink)
                .frame(width: 34, height: 34)
                .background(Circle().fill(tint))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(minutes < 0 ? "15 minutes earlier" : "15 minutes later")
    }

    private func flip(_ icon: String, by days: Int) -> some View {
        Button {
            withAnimation(Theme.bouncy) {
                day = cal.date(byAdding: .day, value: days, to: day) ?? day
            }
            WatchSounds.play(.tap)
        } label: {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(Theme.paper)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Theme.surface))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(days < 0 ? "Previous day" : "Next day")
    }
}

// MARK: - Detail

struct MemoDetailScreen: View {
    let id: UUID
    @EnvironmentObject private var sync: WatchConnectivityManager
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var pickingDue = false
    @State private var confetti = 0

    var body: some View {
        if let memo = sync.memos.first(where: { $0.id == id }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 6) {
                        WatchBadge(category: memo.category, size: 22, filled: true)
                        Text(memo.category.label)
                            .font(Theme.rounded(13, .heavy))
                            .foregroundStyle(memo.category.tint)
                        Spacer()
                        Text(memo.date.formatted(date: .omitted, time: .shortened))
                            .font(Theme.rounded(12, .semibold))
                            .foregroundStyle(Theme.muted)
                    }

                    Text(memo.text)
                        .font(Theme.rounded(18, .bold))
                        .foregroundStyle(Theme.paper)
                        .fixedSize(horizontal: false, vertical: true)

                    if memo.category == .reminder {
                        Button { pickingDue = true } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "calendar")
                                Text(ReminderDue.label(for: memo))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .font(Theme.rounded(14, .heavy))
                            .foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(memo.category.tint))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("When: \(ReminderDue.label(for: memo))")
                    }

                    if memo.category == .todo {
                    Button {
                        let finishesTodos = !memo.isDone
                            && sync.memos.filter { $0.category == .todo && !$0.isDone }.count == 1
                        withAnimation(Theme.bouncy) { sync.perform(.setDone(memo.id, !memo.isDone)) }
                        WatchSounds.play(memo.isDone ? .tap : .done)
                        if finishesTodos { confetti += 1 }
                    } label: {
                        Label(memo.isDone ? "not done" : "done", systemImage: memo.isDone ? "arrow.uturn.backward" : "checkmark")
                            .font(Theme.rounded(15, .heavy))
                            .foregroundStyle(memo.isDone ? Theme.paper : Theme.ink)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(memo.isDone ? Theme.surface : Theme.paper))
                    }
                    .buttonStyle(.plain)
                    }

                    Text("FILE UNDER")
                        .font(Theme.rounded(10, .bold))
                        .tracking(1.2)
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 4)

                    HStack(spacing: 0) {
                        ForEach(MemoCategory.allCases) { cat in
                            Button {
                                let becameReminder = cat == .reminder && memo.category != .reminder
                                withAnimation(Theme.snappy) { sync.perform(.setCategory(memo.id, cat)) }
                                WatchSounds.play(.tap)
                                // Filing it as a reminder asks when.
                                if becameReminder { pickingDue = true }
                            } label: {
                                VStack(spacing: 3) {
                                    WatchBadge(category: cat, size: 32, filled: memo.category == cat)
                                        .scaleEffect(memo.category == cat ? 1.08 : 1)
                                    Text(cat.label)
                                        .font(Theme.rounded(9, .bold))
                                        .foregroundStyle(memo.category == cat ? Theme.paper : Theme.muted)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(cat.label)
                            .accessibilityAddTraits(memo.category == cat ? .isSelected : [])
                        }
                    }

                    Button {
                        confirmDelete = true
                    } label: {
                        Label("delete", systemImage: Icon.delete)
                            .font(Theme.rounded(14, .bold))
                            .foregroundStyle(Theme.danger)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Theme.surface))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                }
                .padding(.horizontal, 4)
            }
            .overlay { ConfettiBurst(trigger: confetti, count: 40).ignoresSafeArea() }
            .sheet(isPresented: $pickingDue) {
                WatchDueSheet(memo: memo) { due, hasTime, alert in
                    withAnimation(Theme.snappy) { sync.perform(.setDue(memo.id, due, hasTime: hasTime, alert: alert)) }
                    WatchSounds.play(.done)
                }
            }
            .sheet(isPresented: $confirmDelete) {
                WatchConfirmDelete(text: memo.text, category: memo.category) {
                    sync.perform(.delete(memo.id))
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { dismiss() }
                }
            }
        } else {
            Text("this thought's gone.")
                .font(Theme.rounded(15, .bold))
                .foregroundStyle(Theme.muted)
        }
    }
}

// MARK: - Stats

struct StatsScreen: View {
    @EnvironmentObject private var sync: WatchConnectivityManager

    var body: some View {
        let stats = MemoStats(memos: sync.memos)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageTitle(text: "your week.")

                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    Text("\(stats.weekTotal)")
                        .font(Theme.display(40))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Glyph(.thought)
                        .fill(MemoCategory.idea.tint)
                        .frame(width: 14, height: 14)
                    Text(stats.weekTotal == 1 ? "thought" : "thoughts")
                        .font(Theme.rounded(14, .bold))
                        .foregroundStyle(Theme.muted)
                }
                .foregroundStyle(Theme.paper)

                weekBars(stats)

                HStack(spacing: 8) {
                    pill(icon: Icon.streak, accent: MemoCategory.reminder.tint,
                         value: "\(stats.streak)", label: "day streak")
                    pill(icon: Icon.peak, accent: MemoCategory.note.tint,
                         value: stats.busiestHour.map(MemoStats.hourLabel) ?? "–", label: "peak hour")
                }

                if stats.total > 0 {
                    categoryRing(stats)
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private func weekBars(_ stats: MemoStats) -> some View {
        let peak = max(stats.week.map(\.count).max() ?? 1, 1)
        return HStack(alignment: .bottom, spacing: 5) {
            ForEach(stats.week) { day in
                let today = Calendar.current.isDateInToday(day.date)
                VStack(spacing: 4) {
                    Capsule()
                        .fill(today ? Theme.paper : Theme.paper.opacity(day.count > 0 ? 0.45 : 0.12))
                        .frame(height: max(5, 42 * CGFloat(day.count) / CGFloat(peak)))
                    Text(String(day.date.formatted(.dateTime.weekday(.narrow))).lowercased())
                        .font(Theme.rounded(10, .bold))
                        .foregroundStyle(today ? Theme.paper : Theme.muted)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.date.formatted(.dateTime.weekday(.wide))): \(day.count)")
            }
        }
        .frame(height: 60, alignment: .bottom)
    }

    private func pill(icon: String, accent: Color, value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .heavy))
                .foregroundStyle(accent)
                .padding(.bottom, 2)
            Text(value)
                .font(Theme.display(20))
                .foregroundStyle(Theme.paper)
            Text(label)
                .font(Theme.rounded(11, .semibold))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.raised))
        .accessibilityElement(children: .combine)
    }

    /// Ring segments use the muted tints; the glyph legend carries identity.
    private func categoryRing(_ stats: MemoStats) -> some View {
        let total = Double(max(stats.total, 1))
        let present = stats.shares.filter { $0.count > 0 }
        // Round caps reach past each end, so the gap leaves room for them.
        let gap = present.count > 1 ? 0.075 : 0
        var start = 0.0
        let segments: [(MemoStats.Share, Double, Double)] = present.map { share in
            let end = start + Double(share.count) / total
            defer { start = end }
            return (share, start, end)
        }

        return HStack(spacing: 12) {
            ZStack {
                ForEach(segments, id: \.0.id) { share, from, to in
                    // A clean circle; segments have soft, round ends.
                    Circle()
                        .trim(from: from + gap / 2, to: max(from + gap / 2 + 0.001, to - gap / 2))
                        .stroke(share.category.tint, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                        .rotationEffect(.degrees(-90))
                }
                Text("\(stats.total)")
                    .font(Theme.display(16))
                    .foregroundStyle(Theme.paper)
            }
            .frame(width: 64, height: 64)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                ForEach(stats.shares) { share in
                    HStack(spacing: 6) {
                        WatchBadge(category: share.category, size: 18)
                        Text(share.category.plural)
                            .font(Theme.rounded(11, .bold))
                            .foregroundStyle(Theme.paper)
                        Spacer(minLength: 0)
                        Text("\(share.count)")
                            .font(Theme.rounded(11, .heavy))
                            .monospacedDigit()
                            .foregroundStyle(Theme.muted)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(share.category.plural): \(share.count)")
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.raised))
    }
}
