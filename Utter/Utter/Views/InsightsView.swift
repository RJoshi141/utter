//
//  InsightsView.swift
//  Utter
//
//  Usage at a glance. Category tints are deliberately muted, so categories are
//  always identified by glyph + name, never by color alone.
//

import SwiftUI
import Charts

struct InsightsView: View {
    @EnvironmentObject private var store: MemoStore
    @State private var selectedDay: Date?

    private var stats: MemoStats { MemoStats(memos: store.memos) }

    var body: some View {
        let stats = stats
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("insights.")
                    .font(Theme.display(36))
                    .tracking(-1)
                    .foregroundStyle(Theme.paper)
                    .padding(.top, 8)
                    .padding(.bottom, 6)

                if stats.total == 0 {
                    empty
                } else {
                    tiles(stats)
                    weekCard(stats)
                    categoryCard(stats)
                    hoursCard(stats)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(Theme.ink.ignoresSafeArea())
    }

    // MARK: Tiles

    private func tiles(_ stats: MemoStats) -> some View {
        HStack(spacing: 10) {
            tile(
                glyph: .thought,
                accent: MemoCategory.note.tint,
                value: "\(stats.weekTotal)",
                label: "thoughts",
                note: stats.weekDelta == 0 ? "same as last" : "\(stats.weekDelta > 0 ? "+" : "")\(stats.weekDelta) vs last"
            )
            tile(
                symbol: Icon.streak,
                accent: MemoCategory.reminder.tint,
                value: "\(stats.streak)",
                label: "day streak",
                note: "best \(stats.longestStreak)"
            )
            tile(
                glyph: .check,
                accent: MemoCategory.todo.tint,
                value: "\(stats.total == 0 ? 0 : Int((Double(stats.doneCount) / Double(stats.total) * 100).rounded()))%",
                label: "done",
                note: "\(stats.doneCount) of \(stats.total)"
            )
        }
    }

    private func tile(glyph: GlyphKind? = nil, symbol: String? = nil, accent: Color,
                      value: String, label: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Group {
                if let glyph {
                    Glyph(glyph).fill(accent)
                } else if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(accent)
                }
            }
            .frame(width: 18, height: 18)
            .padding(.bottom, 4)
            Text(value)
                .font(Theme.display(34))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(Theme.paper)
            Text(label)
                .font(Theme.rounded(13, .bold))
                .foregroundStyle(Theme.paper)
            Text(note)
                .font(Theme.rounded(11, .semibold))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(card)
        .accessibilityElement(children: .combine)
    }

    // MARK: Week

    private func weekCard(_ stats: MemoStats) -> some View {
        let selected = stats.week.first { day in
            selectedDay.map { Calendar.current.isDate($0, inSameDayAs: day.date) } ?? false
        }
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Eyebrow("last 7 days", icon: "calendar")
                Spacer()
                Text(selected.map { "\($0.date.formatted(.dateTime.weekday(.wide)).lowercased()) · \($0.count)" } ?? "\(stats.weekTotal) thoughts")
                    .font(Theme.rounded(13, .bold))
                    .foregroundStyle(Theme.paper)
                    .contentTransition(.numericText())
            }

            Chart(stats.week) { day in
                BarMark(
                    x: .value("Day", day.date, unit: .day),
                    y: .value("Memos", day.count),
                    width: .ratio(0.55)
                )
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
                .foregroundStyle(barStyle(for: day, selected: selected))
                .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide)))
                .accessibilityValue("\(day.count) memos")
            }
            .chartXSelection(value: $selectedDay)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { value in
                    AxisValueLabel {
                        if let date = value.as(Date.self) {
                            Text(String(date.formatted(.dateTime.weekday(.narrow))).lowercased())
                                .font(Theme.rounded(11, .bold))
                                .foregroundStyle(Theme.muted)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(Theme.hairline)
                    AxisValueLabel().foregroundStyle(Theme.muted)
                }
            }
            .frame(height: 150)
            .animation(Theme.snappy, value: selectedDay)
        }
        .padding(16)
        .background(card)
    }

    private func barStyle(for day: MemoStats.Day, selected: MemoStats.Day?) -> Color {
        guard let selected else {
            return Calendar.current.isDateInToday(day.date) ? Theme.paper : Theme.paper.opacity(0.45)
        }
        return day.date == selected.date ? Theme.paper : Theme.paper.opacity(0.25)
    }

    // MARK: Categories

    private func categoryCard(_ stats: MemoStats) -> some View {
        let peak = max(stats.shares.map(\.count).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 12) {
            Eyebrow("what you talk about", icon: Icon.thought)
            ForEach(stats.shares) { share in
                HStack(spacing: 12) {
                    CategoryBadge(category: share.category, size: 26)
                    Text(share.category.plural)
                        .font(Theme.rounded(15, .bold))
                        .foregroundStyle(Theme.paper)
                        .frame(width: 84, alignment: .leading)
                    GeometryReader { geo in
                        Capsule()
                            .fill(share.category.tint)
                            .frame(width: max(6, geo.size.width * CGFloat(share.count) / CGFloat(peak)))
                            .frame(maxHeight: .infinity, alignment: .center)
                    }
                    .frame(height: 10)
                    Text("\(share.count)")
                        .font(Theme.rounded(15, .heavy))
                        .monospacedDigit()
                        .foregroundStyle(Theme.paper)
                        .frame(width: 30, alignment: .trailing)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(share.category.plural): \(share.count)")
            }
        }
        .padding(16)
        .background(card)
        .animation(Theme.snappy, value: stats.shares.map(\.count))
    }

    // MARK: Hours

    private func hoursCard(_ stats: MemoStats) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Eyebrow("when you think out loud", icon: Icon.peak)
                Spacer()
                if let hour = stats.busiestHour {
                    Text("peak \(MemoStats.hourLabel(hour))")
                        .font(Theme.rounded(13, .bold))
                        .foregroundStyle(Theme.paper)
                }
            }

            Chart(Array(stats.hours.enumerated()), id: \.offset) { hour, count in
                BarMark(
                    x: .value("Hour", hour),
                    y: .value("Memos", count),
                    width: .ratio(0.7)
                )
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3))
                .foregroundStyle(hour == stats.busiestHour ? Theme.paper : Theme.paper.opacity(0.35))
                .accessibilityLabel(MemoStats.hourLabel(hour))
                .accessibilityValue("\(count) memos")
            }
            .chartXScale(domain: -0.5...23.5)
            .chartXAxis {
                AxisMarks(values: [0, 6, 12, 18]) { value in
                    AxisValueLabel {
                        if let h = value.as(Int.self) {
                            Text(MemoStats.hourLabel(h))
                                .font(Theme.rounded(11, .bold))
                                .foregroundStyle(Theme.muted)
                        }
                    }
                }
            }
            .chartYAxis(.hidden)
            .frame(height: 90)

            if stats.fromWatchCount > 0 {
                Label("\(Int((Double(stats.fromWatchCount) / Double(stats.total) * 100).rounded()))% captured on your wrist",
                      systemImage: Icon.watch)
                    .font(Theme.rounded(13, .semibold))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(16)
        .background(card)
    }

    // MARK: Pieces

    private var card: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(Theme.raised)
    }

    private var empty: some View {
        VStack(spacing: 14) {
            UtterMark(calm: 0.02, blob: Theme.surface)
                .frame(width: 90, height: 90)
            Text("nothing to count yet.")
                .font(Theme.display(22))
                .foregroundStyle(Theme.paper)
            Text("say a few things and your patterns show up here.")
                .font(Theme.rounded(15, .medium))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }
}
