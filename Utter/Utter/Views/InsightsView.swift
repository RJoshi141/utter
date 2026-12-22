//
//  InsightsView.swift
//  Utter
//
//  Usage at a glance, with a night-sky hero. Kinds are always named next to
//  their orbs, never told apart by colour alone.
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
                    .font(Theme.poster(40))
                    .tracking(-1.5)
                    .foregroundStyle(Theme.onBg)
                    .padding(.top, 8)
                    .padding(.bottom, 6)

                if stats.total == 0 {
                    empty
                } else {
                    hero(stats)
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
        .contentMargins(.bottom, 90, for: .scrollContent)
        .background(NightBackdrop())
    }

    // MARK: Hero

    /// The week at a glance: the count on the shared card, with a soft orb glow.
    private func hero(_ stats: MemoStats) -> some View {
        VStack(alignment: .leading, spacing: 2) {
                Text("this week")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.text2)
                Text("\(stats.weekTotal)")
                    .font(Theme.poster(64))
                    .tracking(-2)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(Theme.fg)
                Text(stats.weekTotal == 1 ? "thought said out loud" : "thoughts said out loud")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.text2)
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 210, alignment: .bottomLeading)
        .background {
            // The shared card, with the orb's glow rising in its corner.
            GeometryReader { geo in
                let w = geo.size.width
                Aura(blur: 50)
                    .frame(width: w * 0.9, height: w * 0.9)
                    .position(x: w * 0.85, y: 40)
                    .opacity(0.8)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .card()
        .accessibilityElement(children: .combine)
    }

    // MARK: Tiles

    private func tiles(_ stats: MemoStats) -> some View {
        HStack(spacing: 10) {
            tile(
                symbol: Icon.thoughts,
                accent: MemoCategory.note.gradient[2],
                value: "\(stats.weekTotal)",
                label: "thoughts",
                note: stats.weekDelta == 0 ? "same as last" : "\(stats.weekDelta > 0 ? "+" : "")\(stats.weekDelta) vs last"
            )
            tile(
                symbol: Icon.streak,
                accent: MemoCategory.reminder.gradient[2],
                value: "\(stats.streak)",
                label: "day streak",
                note: "best \(stats.longestStreak)"
            )
            tile(
                symbol: "checkmark.circle",
                accent: MemoCategory.todo.gradient[2],
                value: "\(stats.total == 0 ? 0 : Int((Double(stats.doneCount) / Double(stats.total) * 100).rounded()))%",
                label: "done",
                note: "\(stats.doneCount) of \(stats.total)"
            )
        }
    }

    private func tile(symbol: String? = nil, accent: Color,
                      value: String, label: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Group {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(accent))
                }
            }
            .padding(.bottom, 6)
            Text(value)
                .font(Theme.display(34))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(Theme.fg)
            Text(label)
                .font(Theme.rounded(13, .medium))
                .foregroundStyle(Theme.fg)
            Text(note)
                .font(Theme.rounded(11, .medium))
                .foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .card()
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
                    .font(Theme.rounded(13, .medium))
                    .foregroundStyle(Theme.fg)
                    .contentTransition(.numericText())
            }

            Chart(stats.week) { day in
                AreaMark(
                    x: .value("Day", day.date, unit: .day),
                    y: .value("Memos", day.count)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(LinearGradient(colors: [Theme.brand[1].opacity(0.22), Theme.brand[1].opacity(0)], startPoint: .top, endPoint: .bottom))
                LineMark(
                    x: .value("Day", day.date, unit: .day),
                    y: .value("Memos", day.count)
                )
                .interpolationMethod(.catmullRom)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .foregroundStyle(Theme.brand[1])
                .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide)))
                .accessibilityValue("\(day.count) memos")
                if day.date == (selected?.date ?? stats.week.last?.date) {
                    PointMark(
                        x: .value("Day", day.date, unit: .day),
                        y: .value("Memos", day.count)
                    )
                    .symbolSize(60)
                    .foregroundStyle(Theme.brand[1])
                }
            }
            .chartXSelection(value: $selectedDay)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { value in
                    AxisValueLabel {
                        if let date = value.as(Date.self) {
                            Text(String(date.formatted(.dateTime.weekday(.narrow))).lowercased())
                                .font(Theme.rounded(11, .medium))
                                .foregroundStyle(Theme.text2)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(Theme.hairline)
                    AxisValueLabel().foregroundStyle(Theme.text2)
                }
            }
            .frame(height: 150)
            .animation(Theme.snappy, value: selectedDay)
        }
        .padding(16)
        .card()
    }

    // MARK: Categories

    private func categoryCard(_ stats: MemoStats) -> some View {
        let total = max(stats.shares.map(\.count).reduce(0, +), 1)
        return VStack(alignment: .leading, spacing: 14) {
            Eyebrow("what you talk about", icon: Icon.thought)
            HStack(alignment: .center, spacing: 16) {
                // A pie of the kinds, each slice in its own gradient.
                Chart(stats.shares) { share in
                    SectorMark(angle: .value("Thoughts", share.count),
                               angularInset: 1.5)
                        .cornerRadius(5)
                        .foregroundStyle(LinearGradient(colors: Array(share.category.gradient.dropFirst()).reversed(),
                                                        startPoint: .topLeading, endPoint: .bottomTrailing))
                        .accessibilityLabel(share.category.plural)
                        .accessibilityValue("\(share.count)")
                }
                .chartLegend(.hidden)
                .frame(width: 124, height: 124)

                VStack(alignment: .leading, spacing: 12) {
                    ForEach(stats.shares) { share in
                        HStack(spacing: 10) {
                            KindOrb(kind: share.category, size: 12)
                            Text(share.category.plural)
                                .font(Theme.rounded(15, .medium))
                                .foregroundStyle(Theme.fg)
                                .lineLimit(1)
                                .fixedSize()
                            Spacer(minLength: 4)
                            Text("\(share.count)")
                                .font(Theme.rounded(15, .medium))
                                .monospacedDigit()
                                .foregroundStyle(Theme.fg)
                            Text("\(Int((Double(share.count) / Double(total) * 100).rounded()))%")
                                .font(Theme.rounded(13, .medium))
                                .monospacedDigit()
                                .foregroundStyle(Theme.text3)
                                .frame(width: 34, alignment: .trailing)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(share.category.plural): \(share.count)")
                    }
                }
            }
        }
        .padding(16)
        .card()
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
                        .font(Theme.rounded(13, .medium))
                        .foregroundStyle(Theme.fg)
                }
            }

            Chart(Array(stats.hours.enumerated()), id: \.offset) { hour, count in
                BarMark(
                    // Decimal, to match the -0.5...23.5 domain (whole numbers there plot nothing).
                    x: .value("Hour", Double(hour)),
                    y: .value("Memos", count),
                    // Fixed: a ratio of the slot is zero on a continuous scale.
                    width: .fixed(8)
                )
                .cornerRadius(3)
                .foregroundStyle(hour == stats.busiestHour ? AnyShapeStyle(LinearGradient(colors: [Theme.brand[1], Theme.brand[2]], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Theme.fg.opacity(0.18)))
                .accessibilityLabel(MemoStats.hourLabel(hour))
                .accessibilityValue("\(count) memos")
            }
            .chartXScale(domain: -0.5...23.5)
            .chartXAxis {
                AxisMarks(values: [0.0, 6, 12, 18]) { value in
                    AxisValueLabel {
                        if let h = value.as(Double.self) {
                            Text(MemoStats.hourLabel(Int(h)))
                                .font(Theme.rounded(11, .medium))
                                .foregroundStyle(Theme.text2)
                        }
                    }
                }
            }
            .chartYAxis(.hidden)
            .frame(height: 90)

            if stats.fromWatchCount > 0 {
                Label("\(Int((Double(stats.fromWatchCount) / Double(stats.total) * 100).rounded()))% captured on your wrist",
                      systemImage: Icon.watch)
                    .font(Theme.rounded(13, .medium))
                    .foregroundStyle(Theme.text2)
            }
        }
        .padding(16)
        .card()
    }

    // MARK: Pieces

    private var empty: some View {
        VStack(spacing: 14) {
            Orb()
                .frame(width: 90, height: 90)
            Text("nothing to count yet.")
                .font(Theme.display(22))
                .foregroundStyle(Theme.onBg)
            Text("say a few things and your patterns show up here.")
                .font(Theme.rounded(15, .medium))
                .foregroundStyle(Theme.onBg2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }
}
