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

    private var todays: [VoiceMemo] {
        sync.memos
            .filter { Calendar.current.isDateInToday($0.date) }
            .sorted { $0.date > $1.date }
    }

    /// Falls back to recent memos so the page is never empty when history exists.
    private var shown: (title: String, memos: [VoiceMemo]) {
        if !todays.isEmpty { return ("today.", todays) }
        return ("recent.", Array(sync.memos.sorted { $0.date > $1.date }.prefix(8)))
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

            ForEach(shown.memos) { memo in
                NavigationLink(value: memo.id) {
                    WatchMemoRow(memo: memo)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 2, bottom: 0, trailing: 2))
                .swipeActions(edge: .leading) {
                    Button {
                        withAnimation(Theme.snappy) { sync.perform(.setDone(memo.id, !memo.isDone)) }
                        WatchSounds.play(memo.isDone ? .tap : .done)
                    } label: {
                        // watchOS repaints swipe icons white; a pre-colored
                        // image keeps it black on the white button.
                        Image(uiImage: Self.blackSymbol(memo.isDone ? "arrow.uturn.backward" : "checkmark"))
                    }
                    // Undo is black on white; marking done is black on white too,
                    // so it reads against the colored card.
                    .tint(Theme.paper)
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

/// One thought on Today: a speech bubble tinted by its category. No rail on the
/// Watch: the carousel list scales rows as they scroll, which would break it.
struct WatchMemoRow: View {
    let memo: VoiceMemo

    var body: some View {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Glyph(memo.isDone ? .check : memo.category.glyphKind)
                        .fill(memo.category.tint)
                        .frame(width: 10, height: 10)
                    Text(memo.category.label)
                        .foregroundStyle(memo.category.tint)
                    Spacer(minLength: 4)
                    Text(memo.date.formatted(date: .omitted, time: .shortened))
                }
                .font(Theme.rounded(10, .bold))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)

                Text(memo.text)
                    .font(Theme.rounded(14, .bold))
                    .foregroundStyle(Theme.paper.opacity(memo.isDone ? 0.4 : 1))
                    .strikethrough(memo.isDone, color: Theme.paper.opacity(0.4))
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                SpeechBubble(radius: 16, tail: 6)
                    .fill(memo.category.tint.opacity(memo.isDone ? 0.07 : 0.2))
            )
            .padding(.leading, 6)
            .animation(Theme.snappy, value: memo.isDone)
    }
}

// MARK: - Detail

struct MemoDetailScreen: View {
    let id: UUID
    @EnvironmentObject private var sync: WatchConnectivityManager
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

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

                    Button {
                        withAnimation(Theme.bouncy) { sync.perform(.setDone(memo.id, !memo.isDone)) }
                        WatchSounds.play(memo.isDone ? .tap : .done)
                    } label: {
                        Label(memo.isDone ? "not done" : "done", systemImage: memo.isDone ? "arrow.uturn.backward" : "checkmark")
                            .font(Theme.rounded(15, .heavy))
                            .foregroundStyle(memo.isDone ? Theme.paper : Theme.ink)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(memo.isDone ? Theme.surface : Theme.paper))
                    }
                    .buttonStyle(.plain)

                    Text("FILE UNDER")
                        .font(Theme.rounded(10, .bold))
                        .tracking(1.2)
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 4)

                    HStack(spacing: 0) {
                        ForEach(MemoCategory.allCases) { cat in
                            Button {
                                withAnimation(Theme.snappy) { sync.perform(.setCategory(memo.id, cat)) }
                                WatchSounds.play(.tap)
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
