//
//  RootTabs.swift
//  Utter
//

import SwiftUI

struct RootTabs: View {
    enum Tab: Hashable { case inbox, insights, settings }

    #if DEBUG
    @State private var selection: Tab = [.inbox, .insights, .settings][min(2, max(0, UserDefaults.standard.integer(forKey: "startTab")))]
    #else
    @State private var selection: Tab = .inbox
    #endif
    @StateObject private var speech = SpeechManager()
    @State private var isCapturing = false
    @State private var captureStart = Date()

    var body: some View {
        TabView(selection: $selection) {
            SwiftUI.Tab("inbox", systemImage: "tray", value: Tab.inbox) {
                HomeView(speech: speech, isCapturing: $isCapturing, captureStart: $captureStart)
            }
            SwiftUI.Tab("insights", systemImage: "chart.line.uptrend.xyaxis", value: Tab.insights) {
                InsightsView()
            }
            SwiftUI.Tab("settings", systemImage: "gearshape", value: Tab.settings) {
                SettingsView()
            }
        }
        .tint(Theme.fg)
        .sensoryFeedback(.selection, trigger: selection)
        // The capture screen covers everything, tab bar and shutter included.
        // Touches pass through to the shutter underneath, so the hold keeps tracking.
        .overlay {
            if isCapturing {
                CaptureOverlay(speech: speech, startedAt: captureStart)
                    .allowsHitTesting(false)
                    .transition(.reveal(from: UnitPoint(x: 0.5, y: 0.82)))
            }
        }
    }
}
