//
//  ReminderAlerts.swift
//  Utter
//
//  Local notifications for reminders that have a date and an alert. Rebuilt
//  from the memo list whenever it changes; the system mirrors them to the Watch.
//

import Foundation
import UserNotifications

enum ReminderAlerts {
    private static let prefix = "utter-reminder-"

    /// The moment a reminder should alert, if it should.
    static func fireDate(for memo: VoiceMemo) -> Date? {
        guard memo.category == .reminder, !memo.isDone,
              let minutes = memo.alert,
              let due = ReminderDue.due(for: memo) else { return nil }
        // All-day reminders count from 9am that day.
        let start = due.hasTime ? due.date
            : Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: due.date) ?? due.date
        let fire = start.addingTimeInterval(TimeInterval(-minutes * 60))
        return fire > .now ? fire : nil
    }

    static func sync(_ memos: [VoiceMemo]) {
        let wanted = memos.compactMap { memo in fireDate(for: memo).map { (memo, $0) } }
        let center = UNUserNotificationCenter.current()
        Task {
            let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: pending)
            guard !wanted.isEmpty else { return }

            let settings = await center.notificationSettings()
            if settings.authorizationStatus == .notDetermined {
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
            }
            for (memo, fire) in wanted {
                let content = UNMutableNotificationContent()
                content.title = "utter."
                content.body = memo.text
                content.subtitle = ReminderDue.label(for: memo)
                content.sound = .default
                let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let request = UNNotificationRequest(
                    identifier: prefix + memo.id.uuidString,
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                )
                try? await center.add(request)
            }
        }
    }
}
