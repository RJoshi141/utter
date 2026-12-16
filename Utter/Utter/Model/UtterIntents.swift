//
//  UtterIntents.swift
//  Utter
//
//  Shortcuts actions: add a thought (it's sorted like a spoken one) and get
//  open reminders, so they can be piped into Reminders, Calendar or anything else.
//

import AppIntents

struct AddThoughtIntent: AppIntent {
    static let title: LocalizedStringResource = "Add a Thought"
    static let description = IntentDescription("Saves a thought to utter. It's sorted into todo, reminder, idea or note automatically.")

    @Parameter(title: "Thought", requestValueDialog: "What's the thought?")
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$text) to utter")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let category = Categorizer.category(for: text)
        MemoStore.shared.add(text, category: category)
        return .result(value: category.label, dialog: "filed under \(category.label).")
    }
}

struct GetRemindersIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Open Reminders"
    static let description = IntentDescription("Returns your open utter reminders, soonest first, with when they're for.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[String]> {
        let reminders = ThoughtOrder.sorted(MemoStore.shared.memos.filter { $0.category == .reminder && !$0.isDone })
        return .result(value: reminders.map { memo in
            let when = ReminderDue.label(for: memo)
            return when == "no date yet" ? memo.text : "\(memo.text) (\(when))"
        })
    }
}

struct UtterShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddThoughtIntent(),
            phrases: ["Add a thought to \(.applicationName)", "Tell \(.applicationName) something"],
            shortTitle: "Add a Thought",
            systemImageName: "bubble.left.fill"
        )
        AppShortcut(
            intent: GetRemindersIntent(),
            phrases: ["Get my \(.applicationName) reminders", "What's coming up in \(.applicationName)"],
            shortTitle: "Open Reminders",
            systemImageName: "bell.fill"
        )
    }
}
