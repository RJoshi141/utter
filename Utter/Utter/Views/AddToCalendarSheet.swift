//
//  AddToCalendarSheet.swift
//  Utter
//
//  Puts a reminder on the calendar from utter's own sheet: the calendar page,
//  a title, the when-picker and an alert, then one tap to add. Uses write-only
//  calendar access, so utter never reads your calendar.
//

import SwiftUI
import EventKit

struct AddToCalendarSheet: View {
    let memo: VoiceMemo
    /// Called with the picked date so the reminder's card can follow it.
    var onAdded: (Date, Bool, Int?) -> Void = { _, _, _ in }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var title: String
    @State private var date: Date
    @State private var hasTime: Bool
    @State private var alert: Int?
    @State private var state: SaveState = .idle

    enum SaveState: Equatable { case idle, saving, added, denied, failed }

    init(memo: VoiceMemo, onAdded: @escaping (Date, Bool, Int?) -> Void = { _, _, _ in }) {
        self.memo = memo
        self.onAdded = onAdded
        _title = State(initialValue: Self.title(for: memo.text))
        _alert = State(initialValue: memo.alert ?? 10)
        let cal = Calendar.current
        if let due = ReminderDue.due(for: memo) {
            _date = State(initialValue: due.date)
            _hasTime = State(initialValue: due.hasTime)
        } else {
            let next = cal.nextDate(after: .now, matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? .now
            _date = State(initialValue: next)
            _hasTime = State(initialValue: true)
        }
    }

    private let tint = MemoCategory.reminder.tint

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("add to calendar.")
                            .font(Theme.display(28))
                            .tracking(-0.8)
                        Text(summary)
                            .font(Theme.rounded(15, .bold))
                            .foregroundStyle(tint)
                            .contentTransition(.numericText())
                    }
                    Spacer()
                    CalendarTile(date: date, size: 64)
                        .rotationEffect(.degrees(4))
                        .animation(Theme.bouncy, value: date)
                }
                .padding(.top, 30)

                TextField("what's it for?", text: $title, axis: .vertical)
                    .font(Theme.rounded(20, .bold))
                    .lineLimit(1...3)
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.surface))
                    .padding(.top, 22)

                Eyebrow("when").padding(.top, 24)
                WhenPicker(date: $date, hasTime: $hasTime)
                    .padding(.top, 10)

                Eyebrow("alert").padding(.top, 24)
                AlertChips(selection: $alert)
                    .padding(.top, 10)

                if state == .denied {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        Text("utter can't add to Calendar yet. tap to allow it in Settings.")
                            .font(Theme.rounded(14, .semibold))
                            .foregroundStyle(Theme.danger)
                            .multilineTextAlignment(.leading)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 18)
                } else if state == .failed {
                    Text("couldn't add it. try again?")
                        .font(Theme.rounded(14, .semibold))
                        .foregroundStyle(Theme.danger)
                        .padding(.top, 18)
                }

                HStack(spacing: 12) {
                    Button { dismiss() } label: {
                        Text("cancel")
                            .font(Theme.rounded(17, .bold))
                            .foregroundStyle(Theme.muted)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 17)
                            .background(Capsule().fill(Theme.surface))
                    }
                    .buttonStyle(PressableStyle())

                    Button { Task { await add() } } label: {
                        PrimaryPill(
                            title: state == .added ? "added" : "add to calendar",
                            systemImage: state == .added ? "checkmark" : "calendar.badge.plus",
                            fill: tint
                        )
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(title.trimmed.isEmpty || state == .saving || state == .added)
                }
                .padding(.top, 28)
                .padding(.bottom, 16)
            }
            .padding(.horizontal, 24)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Theme.paper)
        .presentationDetents([.large])
        .presentationBackground(Theme.raised)
        .presentationCornerRadius(36)
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
        .sensoryFeedback(.success, trigger: state == .added)
    }

    private var summary: String {
        let probe = VoiceMemo(text: "", category: .reminder, due: date, dueHasTime: hasTime)
        return ReminderDue.label(for: probe)
    }

    private func add() async {
        state = .saving
        let store = EKEventStore()
        do {
            guard try await store.requestWriteOnlyAccessToEvents() else {
                state = .denied
                return
            }
            let event = EKEvent(eventStore: store)
            event.title = title.trimmed
            event.notes = memo.text
            event.calendar = store.defaultCalendarForNewEvents
            let cal = Calendar.current
            if hasTime {
                event.startDate = date
                event.endDate = date.addingTimeInterval(30 * 60)
            } else {
                event.isAllDay = true
                event.startDate = cal.startOfDay(for: date)
                event.endDate = event.startDate
            }
            if let minutes = alert {
                // All-day events alert relative to 9am that day.
                let offset = TimeInterval(-minutes * 60) + (hasTime ? 0 : 9 * 3600)
                event.addAlarm(EKAlarm(relativeOffset: offset))
            }
            try store.save(event, span: .thisEvent)
            withAnimation(Theme.bouncy) { state = .added }
            onAdded(date, hasTime, alert)
            try? await Task.sleep(for: .seconds(0.8))
            dismiss()
        } catch {
            print("[utter] calendar add failed: \(error)")
            state = .failed
        }
    }

    /// "remind me to water the plants tomorrow at nine" → "Water the plants tomorrow at nine"
    static func title(for text: String) -> String {
        var title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["remind me to ", "remind me ", "don't forget to ", "dont forget to ", "remember to "] where title.lowercased().hasPrefix(prefix) {
            title = String(title.dropFirst(prefix.count))
            break
        }
        return title.prefix(1).uppercased() + title.dropFirst()
    }
}
