//
//  ReviewSheet.swift
//  Utter
//
//  One sheet for every review: a fresh capture, a Watch clip, or editing a saved memo.
//

import SwiftUI

struct ReviewDraft: Identifiable {
    enum Source {
        case live
        case clip(MemoStore.Clip)
        case edit(VoiceMemo)
    }

    let id = UUID()
    var text: String
    var category: MemoCategory
    var source: Source
    /// The voice was captured but no words came through; ask to type instead.
    var heardNothing = false

    var guessed: MemoCategory { Categorizer.category(for: text) }
}

enum ReviewOutcome {
    /// `due` is only set for reminders.
    case save(text: String, category: MemoCategory, due: Date?, dueHasTime: Bool, alert: Int?)
    case toss
}

struct ReviewSheet: View {
    let draft: ReviewDraft
    let onFinish: (ReviewOutcome) -> Void

    @State private var text: String
    @State private var category: MemoCategory
    @State private var userPicked = false
    @State private var confirmToss = false
    /// A reminder's date. Starts from a picked date, else what the words say.
    @State private var due: Date?
    @State private var dueHasTime = true
    /// Once touched, stop re-reading the date from the words.
    @State private var duePicked = false
    @State private var alert: Int? = 10
    @FocusState private var editing: Bool
    @Namespace private var chipSpace
    @Environment(\.dismiss) private var dismiss

    init(draft: ReviewDraft, onFinish: @escaping (ReviewOutcome) -> Void) {
        self.draft = draft
        self.onFinish = onFinish
        _text = State(initialValue: draft.text)
        _category = State(initialValue: draft.category)
        if case .edit(let memo) = draft.source {
            _userPicked = State(initialValue: true)
            if memo.category == .reminder { _alert = State(initialValue: memo.alert) }
            if memo.due != nil {
                _due = State(initialValue: memo.due)
                _dueHasTime = State(initialValue: memo.dueHasTime)
                _duePicked = State(initialValue: true)
            }
        }
        if !Self.duePickedInitially(draft), let parsed = ReminderDue.parsed(VoiceMemo(text: draft.text, category: .reminder, date: Self.saidDate(draft))) {
            _due = State(initialValue: parsed.date)
            _dueHasTime = State(initialValue: parsed.hasTime)
        }
    }

    private static func duePickedInitially(_ draft: ReviewDraft) -> Bool {
        if case .edit(let memo) = draft.source { return memo.due != nil }
        return false
    }

    private static func saidDate(_ draft: ReviewDraft) -> Date {
        switch draft.source {
        case .edit(let memo): memo.date
        case .clip(let clip): clip.date
        case .live: .now
        }
    }

    private var title: String {
        if draft.heardNothing { return "type it." }
        return switch draft.source {
        case .live: "got it."
        case .clip: "from your watch."
        case .edit: "edit."
        }
    }

    private var tossTitle: String {
        if case .edit = draft.source { return "delete" }
        return "toss"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    Aura(colors: category.gradient, blur: 14)
                        .frame(width: 64, height: 64)
                        .animation(.easeInOut(duration: 0.8), value: category)
                    KindOrb(kind: category, size: 46, live: true)
                        .id(category)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
                .frame(width: 70, height: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Theme.poster(30))
                        .tracking(-1)
                    sourceTag
                }
                Spacer()
            }
            .padding(.top, 26)

            if draft.heardNothing {
                Text("couldn't make out the words. type your thought instead.")
                    .font(Theme.rounded(14, .medium))
                    .foregroundStyle(Theme.onBg2)
                    .padding(.top, 8)
            }

            TextField(draft.heardNothing ? "your thought…" : "say something…", text: $text, axis: .vertical)
                .font(.system(size: 22))
                .foregroundStyle(Theme.fg)
                .lineLimit(2...8)
                .focused($editing)
                .padding(18)
                .card(radius: 22)
                .padding(.top, 18)
                .onChange(of: text) { _, newText in
                    if !duePicked, let parsed = ReminderDue.parsed(VoiceMemo(text: newText, category: .reminder, date: Self.saidDate(draft))) {
                        due = parsed.date
                        dueHasTime = parsed.hasTime
                    }
                    // Keep following the guess until the person picks a category.
                    guard !userPicked else { return }
                    withAnimation(Theme.snappy) { category = Categorizer.category(for: newText) }
                }

            HStack(spacing: 8) {
                Eyebrow("file under", color: Theme.onBg2)
                if !userPicked {
                    Text("✦ guessed")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.onBg2.opacity(0.75))
                        .transition(.opacity)
                }
            }
            .padding(.top, 28)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MemoCategory.allCases) { cat in
                        Chip(title: cat.label, kind: cat, selected: category == cat, namespace: chipSpace) {
                            withAnimation(Theme.snappy) {
                                category = cat
                                userPicked = true
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollClipDisabled()
            .padding(.top, 10)
            .sensoryFeedback(.selection, trigger: category)

            if category == .reminder {
                whenRow
                    .padding(.top, 22)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            Spacer(minLength: 24)

            HStack(spacing: 12) {
                Button {
                    if text.trimmed.isEmpty {
                        onFinish(.toss)
                        dismiss()
                    } else {
                        confirmToss = true
                    }
                } label: {
                    Text(tossTitle)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Theme.danger)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 16)
                        .glass(in: Capsule())
                }
                .buttonStyle(PressableStyle())

                Button {
                    let isReminder = category == .reminder
                    onFinish(.save(text: text.trimmed, category: category, due: isReminder ? due : nil, dueHasTime: dueHasTime, alert: isReminder && due != nil ? alert : nil))
                    dismiss()
                } label: {
                    PrimaryPill(title: "save", systemImage: "arrow.down")
                }
                .buttonStyle(PressableStyle())
                .disabled(text.trimmed.isEmpty)
                .opacity(text.trimmed.isEmpty ? 0.4 : 1)
            }
            .padding(.bottom, 12)
        }
        .foregroundStyle(Theme.onBg)
        .padding(.horizontal, 24)
        .presentationDetents([.large])
        .animation(Theme.snappy, value: category)
        .sheetBackdrop()
        .presentationCornerRadius(36)
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(isLiveWithText)
        .sheet(isPresented: $confirmToss) {
            ConfirmDeleteSheet(
                title: isEdit ? "delete this thought?" : "toss this thought?",
                text: text.trimmed,
                category: category,
                confirmTitle: tossTitle
            ) {
                onFinish(.toss)
                // Let the confirm sheet slide away before closing this one.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { dismiss() }
            }
        }
        .onAppear { if draft.heardNothing { editing = true } }
    }

    /// When a reminder is for: a date, an optional time, or nothing yet.
    @ViewBuilder
    private var whenRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow("when", color: Theme.onBg2)
            if let current = due {
                HStack {
                    Text(ReminderDue.label(for: VoiceMemo(text: "", category: .reminder, due: current, dueHasTime: dueHasTime)))
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Theme.onBg)
                        .contentTransition(.numericText())
                    Spacer()
                    Button {
                        withAnimation(Theme.snappy) { due = nil; duePicked = true }
                    } label: {
                        Text("no date")
                            .font(Theme.rounded(13, .medium))
                            .foregroundStyle(Theme.onBg2)
                    }
                    .buttonStyle(.plain)
                }
                WhenPicker(
                    date: Binding(get: { current }, set: { due = $0; duePicked = true }),
                    hasTime: Binding(get: { dueHasTime }, set: { dueHasTime = $0; duePicked = true })
                )
                Eyebrow("alert", color: Theme.onBg2).padding(.top, 6)
                AlertChips(selection: $alert)
            } else {
                Button {
                    withAnimation(Theme.snappy) {
                        due = Self.suggestedDue()
                        dueHasTime = true
                        duePicked = true
                    }
                } label: {
                    Label("pick a date & time", systemImage: "calendar.badge.plus")
                        .font(Theme.rounded(15, .medium))
                        .foregroundStyle(Theme.isLight ? Color.white : Theme.fg)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .glass(.primary, in: Capsule())
                }
                .buttonStyle(PressableStyle())
            }
        }
        .sensoryFeedback(.selection, trigger: dueHasTime)
    }

    /// Tomorrow at 9am: a sensible first guess.
    static func suggestedDue() -> Date {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: .now)) ?? .now
        return cal.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    private var isEdit: Bool {
        if case .edit = draft.source { return true }
        return false
    }

    private var isLiveWithText: Bool {
        if case .live = draft.source { return !text.trimmed.isEmpty }
        return false
    }

    @ViewBuilder
    private var sourceTag: some View {
        switch draft.source {
        case .clip(let clip):
            Label(clip.date.formatted(date: .omitted, time: .shortened), systemImage: Icon.watch)
                .font(Theme.rounded(13, .medium))
                .foregroundStyle(Theme.onBg2)
        case .edit(let memo):
            Text(memo.date.formatted(.relative(presentation: .named)))
                .font(Theme.rounded(13, .medium))
                .foregroundStyle(Theme.onBg2)
        case .live:
            EmptyView()
        }
    }
}
