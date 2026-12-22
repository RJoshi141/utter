//
//  WatchScreens.swift
//  UtterWatch Watch App
//
//  The pages below the blob: today's list, memo detail, and your week.
//

import SwiftUI
import Charts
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
        Group {
            if filled {
                KindOrb(kind: category, size: size, symbol: !done)
            } else if !Theme.isLight {
                KindOrb(kind: category, size: size, symbol: !done).opacity(0.45)
            } else {
                // Not chosen: a white disc with the glyph in the kind's deep colour.
                Image(systemName: category.glyph)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(category.gradient[2])
                    .frame(width: size, height: size)
                    .background(Circle().fill(.white))
                    .shadow(color: Theme.shadow, radius: 4, y: 2)
            }
        }
            .overlay {
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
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
                Image(systemName: Icon.delete)
                    .font(.system(size: 18))
                    .foregroundStyle(Theme.danger)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Theme.danger.opacity(0.18)))

                Text(title)
                    .font(Theme.display(18))
                    .tracking(-0.4)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.fg)

                HStack(alignment: .top, spacing: 6) {
                    if let category { WatchBadge(category: category, size: 16) }
                    Text("\u{201C}\(text)\u{201D}")
                        .font(Theme.rounded(12, .medium))
                        .foregroundStyle(Theme.text2)
                        .lineLimit(3)
                }

                Button {
                    WatchSounds.play(.toss)
                    onConfirm()
                    dismiss()
                } label: {
                    Label(confirmTitle, systemImage: Icon.delete)
                        .font(Theme.rounded(15, .medium))
                        .foregroundStyle(Theme.fg)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .glass(.primary, tint: Theme.danger, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)

                Button { dismiss() } label: {
                    Text("keep it")
                        .font(Theme.rounded(15, .medium))
                        .foregroundStyle(Theme.fg)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .glass(in: Capsule())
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
            .font(Theme.poster(24))
            .tracking(-0.8)
            .foregroundStyle(Theme.fg)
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
                    .font(Theme.rounded(12, .medium))
                    .foregroundStyle(Theme.text2)
                    .contentTransition(.numericText())
            }
            .listRowBackground(Color.clear)
            // Same left edge as "your week." (a scroll view with 4pt padding).
            .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))

            if sync.outboxCount > 0 {
                Label("\(sync.outboxCount) on the way to your phone", systemImage: "paperplane.fill")
                    .font(Theme.rounded(12, .medium))
                    .foregroundStyle(Theme.text2)
                    .listRowBackground(Color.clear)
            }

            if shown.memos.isEmpty {
                VStack(spacing: 8) {
                    Orb(grain: false, shadow: false)
                        .frame(width: 44, height: 44)
                    Text("swipe up and say something.")
                        .font(Theme.rounded(13, .medium))
                        .foregroundStyle(Theme.text2)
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
                        KindOrb(kind: memo.category, size: 9)
                        Text(memo.category.sectionTitle)
                    }
                    .font(Theme.rounded(12, .medium))
                    .foregroundStyle(Theme.text2)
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
                    .tint(Theme.fg)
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
        .sheet(item: $previewDue) { memo in WatchDueSheet(memo: memo) { _, _, _ in }.containerBackground(for: .navigation) { MistBackdrop() } }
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
        let config = UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)
        return (UIImage(systemName: name, withConfiguration: config) ?? UIImage())
            .withTintColor(.black, renderingMode: .alwaysOriginal)
    }
}

/// One thought on Today, in its category's style. Each row stands alone: the
/// carousel list scales rows as they scroll, so nothing may span two rows.
struct WatchThought: View {
    let memo: VoiceMemo

    var body: some View {
        ThoughtRow(memo: memo, compact: true)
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
                    Image(systemName: "bell").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.isLight ? tint.mix(with: .black, by: 0.25) : tint)
                    Text("when?")
                        .font(Theme.display(19))
                        .foregroundStyle(Theme.fg)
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
                            .font(Theme.rounded(12, .medium))
                            .foregroundStyle(Theme.isLight ? tint.mix(with: .black, by: 0.25) : tint)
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
                            .font(Theme.rounded(20, .medium))
                            .foregroundStyle(Theme.fg)
                            .contentTransition(.numericText())
                            .frame(maxWidth: .infinity)
                        stepper("plus", by: 15)
                    }
                    .transition(.opacity)
                }

                Group {
                    HStack(spacing: 4) {
                        Image(systemName: "bell.fill").font(.system(size: 9, weight: .medium))
                        Text("ALERT")
                    }
                    .font(Theme.rounded(10, .medium))
                    .tracking(1)
                    .foregroundStyle(Theme.text2)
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
                        .font(Theme.rounded(15, .medium))
                        .foregroundStyle(Theme.fg)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .glass(.primary, tint: tint, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 2)

                Button {
                    onSet(nil, true, nil)
                    dismiss()
                } label: {
                    Text("no date")
                        .font(Theme.rounded(13, .medium))
                        .foregroundStyle(Theme.text2)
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
                .font(Theme.rounded(13, .medium))
                .foregroundStyle(selected ? Color.black : Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .outlinePill(selected: selected, in: Capsule())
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
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.fg)
                .frame(width: 34, height: 34)
                .glass(.primary, tint: tint, in: Circle())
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
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.fg)
                .frame(width: 34, height: 34)
                .glass(in: Circle())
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
                    // As on iPhone's edit sheet: the kind's orb, "edit.", when it was said.
                    HStack(spacing: 8) {
                        KindOrb(kind: memo.category, size: 26, live: true)
                            .id(memo.category)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("edit.")
                                .font(Theme.poster(20))
                                .foregroundStyle(.white)
                            Text(memo.date.formatted(.relative(presentation: .named)))
                                .font(Theme.rounded(11, .medium))
                                .foregroundStyle(Theme.text2)
                        }
                        Spacer()
                    }

                    // The thought on a solid white card, ink text.
                    Text(memo.text)
                        .font(Theme.rounded(16, .medium))
                        .foregroundStyle(Color(hex: "16161A"))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white))

                    if memo.category == .reminder {
                        Button { pickingDue = true } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "calendar")
                                Text(ReminderDue.label(for: memo))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .font(Theme.rounded(14, .medium))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .outlinePill(selected: false, in: Capsule())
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
                            .font(Theme.rounded(15, .medium))
                            .foregroundStyle(memo.isDone ? Color.white : Color.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .outlinePill(selected: !memo.isDone, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    }

                    Text("file under")
                        .font(Theme.rounded(12, .medium))
                        .foregroundStyle(Theme.text2)
                        .padding(.top, 4)

                    // Kind pills, as on iPhone: outlined, solid white when chosen.
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                        ForEach(MemoCategory.allCases) { cat in
                            let chosen = memo.category == cat
                            Button {
                                let becameReminder = cat == .reminder && memo.category != .reminder
                                withAnimation(Theme.snappy) { sync.perform(.setCategory(memo.id, cat)) }
                                WatchSounds.play(.tap)
                                // Filing it as a reminder asks when.
                                if becameReminder { pickingDue = true }
                            } label: {
                                HStack(spacing: 5) {
                                    KindOrb(kind: cat, size: 9)
                                    Text(cat.label)
                                        .font(Theme.rounded(12, .medium))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                }
                                .foregroundStyle(chosen ? Color.black : Color.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .outlinePill(selected: chosen, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(cat.label)
                            .accessibilityAddTraits(chosen ? .isSelected : [])
                        }
                    }

                    Button {
                        confirmDelete = true
                    } label: {
                        Label("delete", systemImage: Icon.delete)
                            .font(Theme.rounded(14, .medium))
                            .foregroundStyle(Theme.danger)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .outlinePill(selected: true, in: Capsule())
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
                .containerBackground(for: .navigation) { MistBackdrop() }
            }
            .sheet(isPresented: $confirmDelete) {
                WatchConfirmDelete(text: memo.text, category: memo.category) {
                    sync.perform(.delete(memo.id))
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { dismiss() }
                }
            }
        } else {
            Text("this thought's gone.")
                .font(Theme.rounded(15, .medium))
                .foregroundStyle(Theme.text2)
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
                        .font(Theme.poster(42))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Orb(grain: false, shadow: false)
                        .frame(width: 12, height: 12)
                    Text(stats.weekTotal == 1 ? "thought" : "thoughts")
                        .font(Theme.rounded(14, .medium))
                        .foregroundStyle(Theme.text2)
                }
                .foregroundStyle(Theme.fg)

                weekBars(stats)

                HStack(spacing: 8) {
                    pill(icon: Icon.streak, accent: MemoCategory.reminder.gradient[2],
                         value: "\(stats.streak)", label: "day streak")
                    pill(icon: Icon.peak, accent: MemoCategory.note.gradient[2],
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
                        .fill(today
                              ? AnyShapeStyle(LinearGradient(colors: [Theme.brand[2], Theme.brand[1]], startPoint: .top, endPoint: .bottom))
                              : AnyShapeStyle(Theme.fg.opacity(day.count > 0 ? 0.35 : 0.12)))
                        .frame(height: max(5, 42 * CGFloat(day.count) / CGFloat(peak)))
                    Text(String(day.date.formatted(.dateTime.weekday(.narrow))).lowercased())
                        .font(Theme.rounded(10, .medium))
                        .foregroundStyle(today ? Theme.fg : Theme.text2)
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
            Text(value)
                .font(Theme.display(20))
                .foregroundStyle(Theme.fg)
            Text(label)
                .font(Theme.rounded(11, .medium))
                .foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .glass(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// Ring segments use the muted tints; the glyph legend carries identity.
    private func categoryRing(_ stats: MemoStats) -> some View {
        HStack(spacing: 12) {
            // A pie of the kinds, as on iPhone: each slice in its own gradient.
            Chart(stats.shares) { share in
                SectorMark(angle: .value("Thoughts", share.count), angularInset: 1.5)
                    .cornerRadius(3)
                    .foregroundStyle(LinearGradient(colors: Array(share.category.gradient.dropFirst()).reversed(),
                                                    startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .chartLegend(.hidden)
            .frame(width: 64, height: 64)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                ForEach(stats.shares) { share in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(share.category.gradient[2])
                            .frame(width: 7, height: 7)
                        Text(share.category.plural)
                            .font(Theme.rounded(11, .medium))
                            .foregroundStyle(Theme.fg)
                        Spacer(minLength: 0)
                        Text("\(share.count)")
                            .font(Theme.rounded(11, .medium))
                            .monospacedDigit()
                            .foregroundStyle(Theme.text2)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(share.category.plural): \(share.count)")
                }
            }
        }
        .padding(10)
        .glass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
