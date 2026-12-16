//
//  WhenPicker.swift
//  Utter
//
//  Picking when a reminder is for, in utter's own style: a strip of
//  calendar-page days, then time-of-day chips. Used by the review sheet and
//  the add-to-calendar sheet.
//

import SwiftUI

struct WhenPicker: View {
    @Binding var date: Date
    @Binding var hasTime: Bool

    @State private var showCalendar = false
    @State private var showClock = false
    @State private var scrolledDay: Date?
    @Namespace private var space

    private let tint = MemoCategory.reminder.tint
    private let cal = Calendar.current

    /// Today and the next two weeks.
    private var days: [Date] {
        let today = cal.startOfDay(for: .now)
        return (0..<14).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
    }

    private struct Preset: Identifiable {
        let label: String
        let icon: String
        let hour: Int
        var id: Int { hour }
    }

    private let presets = [
        Preset(label: "9 am", icon: "sunrise.fill", hour: 9),
        Preset(label: "noon", icon: "sun.max.fill", hour: 12),
        Preset(label: "3 pm", icon: "sun.haze.fill", hour: 15),
        Preset(label: "6 pm", icon: "sunset.fill", hour: 18),
        Preset(label: "8 pm", icon: "moon.fill", hour: 20),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            dayStrip
            if showCalendar {
                DatePicker("day", selection: dayBinding, in: cal.startOfDay(for: .now)..., displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .tint(tint)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.surface))
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            timeChips
            if showClock && hasTime {
                DatePicker("time", selection: $date, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                    .frame(height: 130)
                    .clipped()
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.surface))
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(Theme.snappy, value: showCalendar)
        .animation(Theme.snappy, value: showClock)
        .animation(Theme.snappy, value: hasTime)
        .sensoryFeedback(.selection, trigger: date)
    }

    // MARK: Days

    private var dayStrip: some View {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(days, id: \.self) { day in
                        dayPage(day)
                            .id(day)
                    }
                    Button {
                        showCalendar.toggle()
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: showCalendar ? "chevron.up" : "calendar")
                                .font(.system(size: 18, weight: .bold))
                            Text(showCalendar ? "less" : "more")
                                .font(Theme.rounded(11, .heavy))
                        }
                        .foregroundStyle(Theme.paper)
                        .frame(width: 58, height: 70)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surface))
                    }
                    .buttonStyle(PressableStyle(scale: 0.92))
                    .accessibilityLabel(showCalendar ? "Hide calendar" : "Pick another day")
                }
                .padding(.vertical, 2)
                .scrollTargetLayout()
            }
            .scrollClipDisabled()
            .scrollPosition(id: $scrolledDay, anchor: .center)
            .onAppear { scrolledDay = cal.startOfDay(for: date) }
    }

    private func dayPage(_ day: Date) -> some View {
        let selected = cal.isDate(day, inSameDayAs: date)
        let label: String = cal.isDateInToday(day) ? "today"
            : cal.isDateInTomorrow(day) ? "tmrw"
            : day.formatted(.dateTime.weekday(.abbreviated)).lowercased()
        return Button {
            dayBinding.wrappedValue = day
        } label: {
            VStack(spacing: 0) {
                Text(label)
                    .font(Theme.rounded(11, .black))
                    .foregroundStyle(selected ? Theme.ink : Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(selected ? tint : Theme.paper.opacity(0.06))
                Text(day.formatted(.dateTime.day()))
                    .font(Theme.rounded(24, .black))
                    .foregroundStyle(selected ? Theme.ink : Theme.paper)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(selected ? Theme.sheet : Theme.surface)
            }
            .frame(width: 52, height: 70)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .scaleEffect(selected ? 1.06 : 1)
        }
        .buttonStyle(PressableStyle(scale: 0.92))
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// Changes the day, keeping the time of day.
    private var dayBinding: Binding<Date> {
        Binding(
            get: { date },
            set: { day in
                let t = cal.dateComponents([.hour, .minute], from: date)
                date = cal.date(bySettingHour: t.hour ?? 9, minute: t.minute ?? 0, second: 0, of: day) ?? day
            }
        )
    }

    // MARK: Times

    private var timeChips: some View {
        let hour = cal.component(.hour, from: date)
        let minute = cal.component(.minute, from: date)
        let onPreset = minute == 0 && presets.contains { $0.hour == hour }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("all day", icon: "sun.horizon.fill", selected: !hasTime) {
                    hasTime = false
                    showClock = false
                }
                ForEach(presets) { preset in
                    chip(preset.label, icon: preset.icon, selected: hasTime && minute == 0 && hour == preset.hour) {
                        hasTime = true
                        showClock = false
                        date = cal.date(bySettingHour: preset.hour, minute: 0, second: 0, of: date) ?? date
                    }
                }
                chip(hasTime && !onPreset ? date.formatted(date: .omitted, time: .shortened).lowercased() : "other",
                     icon: "clock.fill",
                     selected: hasTime && (!onPreset || showClock)) {
                    hasTime = true
                    showClock.toggle()
                }
            }
            .padding(.vertical, 2)
        }
        .scrollClipDisabled()
    }

    private func chip(_ title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                Text(title)
                    .font(Theme.rounded(14, .heavy))
            }
            .foregroundStyle(selected ? Theme.ink : Theme.paper)
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background {
                if selected {
                    Capsule().fill(tint).matchedGeometryEffect(id: "time", in: space)
                } else {
                    Capsule().fill(Theme.surface)
                }
            }
        }
        .buttonStyle(PressableStyle(scale: 0.92))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// none · at time · 10 min · 1 hr. `selection` is minutes before; nil is none.
struct AlertChips: View {
    @Binding var selection: Int?

    static let options: [(label: String, minutes: Int?)] = [("none", nil), ("at time", 0), ("10 min", 10), ("1 hr", 60)]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Self.options, id: \.label) { option in
                let selected = selection == option.minutes
                Button { selection = option.minutes } label: {
                    Text(option.label)
                        .font(Theme.rounded(14, .heavy))
                        .foregroundStyle(selected ? Theme.ink : Theme.paper)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(selected ? MemoCategory.reminder.tint : Theme.surface))
                }
                .buttonStyle(PressableStyle(scale: 0.92))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}
