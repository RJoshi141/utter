//
//  SettingsView.swift
//  Utter
//

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: MemoStore
    @EnvironmentObject private var connectivity: PhoneConnectivityManager
    @AppStorage(MemoStore.reviewWatchClipsKey) private var reviewWatchClips = false
    @AppStorage("hasOnboarded") private var hasOnboarded = true
    @State private var confirmClear = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("settings.")
                    .font(Theme.display(36))
                    .tracking(-1)
                    .foregroundStyle(Theme.paper)
                    .padding(.top, 8)

                group("apple watch") {
                    statusRow("paired", on: connectivity.isPaired)
                    divider
                    statusRow("utter installed on watch", on: connectivity.isWatchAppInstalled)
                    divider
                    statusRow("watch in reach", on: connectivity.isReachable)
                    divider
                    Toggle(isOn: $reviewWatchClips) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("review watch notes first")
                                .font(Theme.rounded(16, .bold))
                            Text(reviewWatchClips
                                 ? "watch notes wait for you in the inbox."
                                 : "watch notes are filed automatically.")
                                .font(Theme.rounded(13, .medium))
                                .foregroundStyle(Theme.muted)
                                .contentTransition(.opacity)
                        }
                    }
                    .tint(Theme.paper)
                    .padding(.vertical, 12)
                }

                group("your notes") {
                    ShareLink(item: exportText, subject: Text("utter notes")) {
                        row("export as text", systemImage: "square.and.arrow.up")
                    }
                    divider
                    Button { confirmClear = true } label: {
                        row("clear done (\(store.memos.filter(\.isDone).count))", systemImage: "checkmark.circle")
                    }
                    .disabled(!store.memos.contains(where: \.isDone))
                    .confirmationDialog("clear every finished note?", isPresented: $confirmClear, titleVisibility: .visible) {
                        Button("clear done", role: .destructive) {
                            withAnimation(Theme.snappy) { store.deleteDone() }
                        }
                    }
                }

                group("utter") {
                    Button {
                        withAnimation(.smooth) { hasOnboarded = false }
                    } label: {
                        row("replay the intro", systemImage: "sparkles")
                    }
                }

                VStack(spacing: 10) {
                    Wordmark(size: 28, breathing: false)
                    Text("say it. we'll sort it. · v\(version)")
                        .font(Theme.rounded(12, .semibold))
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Theme.paper)
        .background(Theme.ink.ignoresSafeArea())
        .buttonStyle(.plain)
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    private var exportText: String {
        store.memos.map { memo in
            "[\(memo.isDone ? "x" : " ")] \(memo.category.label) · \(memo.date.formatted(date: .abbreviated, time: .shortened))\n\(memo.text)"
        }
        .joined(separator: "\n\n")
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow(title).padding(.leading, 6)
            VStack(spacing: 0) { content() }
                .padding(.horizontal, 16)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Theme.raised)
                )
        }
    }

    private var divider: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1)
    }

    private func statusRow(_ title: String, on: Bool) -> some View {
        HStack {
            Text(title).font(Theme.rounded(16, .bold))
            Spacer()
            HStack(spacing: 6) {
                Circle()
                    .fill(on ? Theme.paper : Theme.surface)
                    .overlay(Circle().strokeBorder(Theme.muted.opacity(on ? 0 : 1)))
                    .frame(width: 8, height: 8)
                Text(on ? "yes" : "no")
                    .font(Theme.rounded(14, .semibold))
                    .foregroundStyle(on ? Theme.paper : Theme.muted)
            }
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }

    private func row(_ title: String, systemImage: String) -> some View {
        HStack {
            Text(title).font(Theme.rounded(16, .bold))
            Spacer()
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.muted)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}
