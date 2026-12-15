//
//  HomeView.swift
//  Utter
//
//  Home is the inbox: filters, memos grouped by day, and the blob shutter.
//

import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: MemoStore
    /// Owned by RootTabs so the capture screen can cover the tab bar without
    /// changing this view's layout mid-hold (which would cancel the gesture).
    @ObservedObject var speech: SpeechManager
    @Binding var isCapturing: Bool
    @Binding var captureStart: Date

    @State private var filter: MemoCategory? = nil
    @State private var draft: ReviewDraft?
    @State private var pressStart: Date?
    @State private var toast: String?
    @State private var toastCategory: MemoCategory?
    @State private var pendingDelete: VoiceMemo?
    @State private var pendingClipToss: MemoStore.Clip?
    @State private var savedCount = 0
    @State private var showPermissionAlert = false
    @Namespace private var chipSpace
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()

            VStack(spacing: 0) {
                header
                filterBar
                list
            }

        }
        .safeAreaInset(edge: .bottom, spacing: 0) { shutterBar }
        .sheet(item: $draft) { draft in
            ReviewSheet(draft: draft) { outcome in finish(draft, with: outcome) }
        }
        .sheet(item: $pendingDelete) { memo in
            ConfirmDeleteSheet(text: memo.text, category: memo.category) {
                withAnimation(Theme.snappy) { store.delete(memo) }
            }
        }
        .sheet(item: $pendingClipToss) { clip in
            ConfirmDeleteSheet(title: "toss this recording?", text: "a watch recording from \(clip.date.formatted(date: .omitted, time: .shortened))", confirmTitle: "toss") {
                withAnimation(Theme.snappy) { store.resolve(clip) }
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: isCapturing) { _, now in now }
        .sensoryFeedback(.success, trigger: savedCount)
        .alert("utter needs your mic", isPresented: $showPermissionAlert) {
            Button("open settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("not now", role: .cancel) {}
        } message: {
            Text("Turn on Microphone and Speech Recognition for utter in Settings to talk to it.")
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .lastTextBaseline) {
            Wordmark(size: 36)
            Spacer()
            Text(greeting)
                .font(Theme.rounded(14, .semibold))
                .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 22)
        .padding(.top, 8)
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "morning."
        case 12..<17: "afternoon."
        case 17..<22: "evening."
        default: "up late?"
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: "all", count: store.count(of: nil), glyph: .thought, selected: filter == nil, namespace: chipSpace) {
                    withAnimation(Theme.snappy) { filter = nil }
                }
                ForEach(MemoCategory.allCases) { cat in
                    Chip(
                        title: cat.label,
                        count: store.count(of: cat),
                        glyph: cat.glyphKind,
                        tint: cat.tint,
                        selected: filter == cat,
                        namespace: chipSpace
                    ) {
                        withAnimation(Theme.snappy) { filter = filter == cat ? nil : cat }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
        }
        .sensoryFeedback(.selection, trigger: filter)
    }

    // MARK: List

    private var visibleMemos: [VoiceMemo] {
        guard let filter else { return store.memos }
        return store.memos.filter { $0.category == filter }
    }

    private var sections: [(title: String, memos: [VoiceMemo])] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: visibleMemos) { cal.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { day in
            let title: String
            if cal.isDateInToday(day) { title = "today" }
            else if cal.isDateInYesterday(day) { title = "yesterday" }
            else { title = day.formatted(.dateTime.month(.abbreviated).day()).lowercased() }
            return (title, grouped[day]!.sorted { $0.date > $1.date })
        }
    }

    private var list: some View {
        List {
            if !store.clips.isEmpty {
                Section {
                    ForEach(store.clips) { clip in
                        ClipCard(
                            clip: clip,
                            onReview: { review(clip) },
                            onRetry: { store.retry(clip) },
                            onToss: { pendingClipToss = clip }
                        )
                        .listRowStyle()
                    }
                } header: {
                    sectionHeader("from your watch", icon: Icon.watch)
                }
            }

            ForEach(sections, id: \.title) { section in
                Section {
                    ForEach(section.memos) { memo in
                        MemoRow(memo: memo) {
                            withAnimation(Theme.snappy) { store.toggleDone(memo) }
                        }
                        .onTapGesture { edit(memo) }
                        .swipeActions(edge: .leading) {
                            Button {
                                withAnimation(Theme.snappy) { store.toggleDone(memo) }
                            } label: {
                                // iOS repaints swipe icons white; a pre-colored image
                                // keeps it black on the white button (same as the Watch).
                                Image(uiImage: Self.blackSymbol(memo.isDone ? "arrow.uturn.backward" : "checkmark"))
                                    .accessibilityLabel(memo.isDone ? "undo" : "done")
                            }
                            .tint(Theme.paper)
                        }
                        .swipeActions(edge: .trailing) {
                            Button {
                                pendingDelete = memo
                            } label: {
                                Image(systemName: Icon.delete)
                                    .accessibilityLabel("delete")
                            }
                            .tint(Theme.danger)
                        }
                        .listRowStyle()
                    }
                } header: {
                    sectionHeader(section.title)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.hidden)
        .overlay {
            if visibleMemos.isEmpty && store.clips.isEmpty { emptyState }
        }
        .animation(Theme.snappy, value: store.memos)
        .animation(Theme.snappy, value: store.clips)
        .animation(Theme.snappy, value: filter)
    }

    private func sectionHeader(_ title: String, icon: String? = nil) -> some View {
        Eyebrow(title, icon: icon)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            .padding(.top, 6)
            .listRowInsets(EdgeInsets(top: 0, leading: 22, bottom: 4, trailing: 22))
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            UtterMark(calm: 0.02, blob: Theme.surface)
                .frame(width: 96, height: 96)
            VStack(spacing: 6) {
                Text(filter.map { "no \($0.plural) yet." } ?? "nothing here. yet.")
                    .font(Theme.display(24))
                    .foregroundStyle(Theme.paper)
                Text("hold the blob and say a thought out loud.")
                    .font(Theme.rounded(15, .medium))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.bottom, 40)
        .transition(.opacity)
    }

    // MARK: Shutter

    private var shutterBar: some View {
        VStack(spacing: 10) {
            ZStack {
                if let toast {
                    HStack(spacing: 7) {
                        if let toastCategory {
                            Glyph(toastCategory.glyphKind)
                                .frame(width: 14, height: 14)
                        }
                        Text(toast)
                    }
                    .font(Theme.rounded(14, .heavy))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(toastCategory?.tint ?? Theme.paper))
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .frame(height: 34)

            UtterMark(level: pressStart == nil ? 0 : speech.levels.recentLevel)
                .frame(width: 88, height: 88)
                .scaleEffect(pressStart == nil ? 1 : 0.9)
                .animation(.spring(response: 0.3, dampingFraction: 0.55), value: pressStart == nil)
                .contentShape(Circle())
                .gesture(holdToTalk)
                .accessibilityElement()
                .accessibilityLabel("Record")
                .accessibilityHint("Hold to talk, let go to save.")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { toggleForAccessibility() }

            Text("hold to talk")
                .font(Theme.rounded(12, .bold))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background {
            LinearGradient(colors: [Theme.ink.opacity(0), Theme.ink, Theme.ink], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }

    private var holdToTalk: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard pressStart == nil else { return }
                pressStart = .now
                beginCapture()
            }
            .onEnded { _ in
                let held = pressStart.map { Date.now.timeIntervalSince($0) >= 0.3 } ?? false
                pressStart = nil
                endCapture(held: held)
            }
    }

    private func beginCapture() {
        switch speech.readiness {
        case .denied:
            showPermissionAlert = true
            return
        case .undetermined:
            speech.requestPermissions()
            return
        case .ready:
            break
        }
        do {
            try speech.startRecording()
            captureStart = .now
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { isCapturing = true }
        } catch {
            show("mic's busy. try again")
        }
    }

    private func endCapture(held: Bool) {
        guard isCapturing else { return }
        guard held else {
            speech.cancel()
            withAnimation(Theme.snappy) { isCapturing = false }
            show("hold to talk")
            return
        }
        speech.stopRecording { text in
            withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) { isCapturing = false }
            let text = text.trimmed
            guard !text.isEmpty else {
                // Don't lose the moment: let them type what they said.
                draft = ReviewDraft(text: "", category: .note, source: .live, heardNothing: true)
                return
            }
            draft = ReviewDraft(text: text, category: Categorizer.category(for: text), source: .live)
        }
    }

    private func toggleForAccessibility() {
        if isCapturing {
            endCapture(held: true)
        } else {
            beginCapture()
        }
    }

    // MARK: Review

    private func review(_ clip: MemoStore.Clip) {
        guard case .ready(let text) = clip.status else { return }
        draft = ReviewDraft(text: text, category: Categorizer.category(for: text), source: .clip(clip))
    }

    private func edit(_ memo: VoiceMemo) {
        draft = ReviewDraft(text: memo.text, category: memo.category, source: .edit(memo))
    }

    private func finish(_ draft: ReviewDraft, with outcome: ReviewOutcome) {
        withAnimation(Theme.bouncy) {
            switch (draft.source, outcome) {
            case (.live, .save(let text, let category)):
                store.add(text, category: category)
                saved(category)
            case (.live, .toss):
                speech.transcript = ""
            case (.clip(let clip), .save(let text, let category)):
                store.add(text, category: category, fromWatch: true)
                store.resolve(clip)
                saved(category)
            case (.clip(let clip), .toss):
                store.resolve(clip)
            case (.edit(var memo), .save(let text, let category)):
                memo.text = text
                memo.category = category
                store.update(memo)
            case (.edit(let memo), .toss):
                store.delete(memo)
            }
        }
    }

    private func saved(_ category: MemoCategory) {
        savedCount += 1
        if let filter, filter != category { self.filter = nil }
        show("filed under \(category.label)", category: category)
    }

    private func show(_ message: String, category: MemoCategory? = nil) {
        withAnimation(Theme.bouncy) {
            toast = message
            toastCategory = category
        }
        let current = message
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            if toast == current { withAnimation(Theme.snappy) { toast = nil } }
        }
    }
}

private extension View {
    func listRowStyle() -> some View {
        listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 5, leading: 18, bottom: 5, trailing: 18))
    }
}

extension HomeView {
    static func blackSymbol(_ name: String) -> UIImage {
        let config = UIImage.SymbolConfiguration(pointSize: 20, weight: .heavy)
        return (UIImage(systemName: name, withConfiguration: config) ?? UIImage())
            .withTintColor(.black, renderingMode: .alwaysOriginal)
    }
}
