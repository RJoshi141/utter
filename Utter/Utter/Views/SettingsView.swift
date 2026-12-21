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
                    .font(Theme.poster(40))
                    .tracking(-1.5)
                    .foregroundStyle(Theme.fg)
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
                                .font(Theme.body)
                            Text(reviewWatchClips
                                 ? "watch notes wait for you in the inbox."
                                 : "watch notes are filed automatically.")
                                .font(Theme.rounded(13, .medium))
                                .foregroundStyle(Theme.text2)
                                .contentTransition(.opacity)
                        }
                    }
                    .tint(Theme.brand[1])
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

                VStack(spacing: 14) {
                    ZStack {
                        Aura(blur: 24).frame(width: 110, height: 110)
                        Orb().frame(width: 60, height: 60)
                    }
                    .frame(width: 150, height: 120)
                    Wordmark(size: 28)
                    Text("say it. we'll sort it. · v\(version)")
                        .font(Theme.rounded(12, .medium))
                        .foregroundStyle(Theme.text2)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .contentMargins(.bottom, 90, for: .scrollContent)
        .foregroundStyle(Theme.fg)
        .background(NightBackdrop())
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
                .card()
        }
    }

    private var divider: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1)
    }

    private func statusRow(_ title: String, on: Bool) -> some View {
        HStack {
            Text(title).font(Theme.body)
            Spacer()
            HStack(spacing: 6) {
                Group {
                    if on {
                        KindOrb(kind: .todo, size: 10)
                    } else {
                        Circle().strokeBorder(Theme.text3, lineWidth: 1).frame(width: 10, height: 10)
                    }
                }
                Text(on ? "yes" : "no")
                    .font(Theme.rounded(14, .medium))
                    .foregroundStyle(on ? Theme.fg : Theme.text2)
            }
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }

    private func row(_ title: String, systemImage: String) -> some View {
        HStack {
            Text(title).font(Theme.body)
            Spacer()
            Image(systemName: systemImage)
                .font(.system(size: 14))
                .foregroundStyle(Theme.fg)
                .frame(width: 32, height: 32)
                .glass(in: Circle())
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}
