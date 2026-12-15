//
//  ContentView.swift
//  Utter
//
//  Created by Ritika Joshi on 3/14/26.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var connectivity: PhoneConnectivityManager
    @StateObject private var store = MemoStore()
    @AppStorage("hasOnboarded") private var hasOnboarded = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()

            if hasOnboarded {
                RootTabs()
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
            } else {
                OnboardingView {
                    SpeechManager().requestPermissions()
                    withAnimation(.smooth(duration: 0.5)) { hasOnboarded = true }
                }
                .transition(.opacity)
            }
        }
        .environmentObject(store)
        .preferredColorScheme(.dark)
        .tint(Theme.paper)
        .onReceive(connectivity.receivedFiles) { store.ingest($0) }
        .onReceive(connectivity.watchActions) { action in
            withAnimation(Theme.snappy) { store.apply(action) }
        }
        .onReceive(store.$memos) { connectivity.push(memos: $0) }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { store.scanRecordings() }
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(PhoneConnectivityManager())
}
