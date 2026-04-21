//
//  AurisApp.swift
//  Auris
//
//  Created by Arpit Garg on 20/04/26.
//

import SwiftUI

@main
struct AurisApp: App {
    @StateObject private var dataStore = DataStore.shared
    @StateObject private var ttsEngine = TTSEngine.shared
    @StateObject private var alertManager = AlertManager.shared
    
    @AppStorage("auris.hasSeenModelDownloadOnboarding") private var hasSeenModelDownloadOnboarding = false

    var body: some Scene {
        WindowGroup {
            ZStack {
                if !dataStore.settings.modelIsDownloaded && !hasSeenModelDownloadOnboarding {
                    ModelDownloadView(
                        onSkip: {
                            hasSeenModelDownloadOnboarding = true
                        },
                        onCompleted: {
                            hasSeenModelDownloadOnboarding = true
                        }
                    )
                    .transition(.opacity)
                    .zIndex(10)
                } else {
                    AppShell()
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut, value: hasSeenModelDownloadOnboarding)
            .environmentObject(dataStore)
            .environmentObject(ttsEngine)
            .environmentObject(alertManager)
        }
        .windowStyle(.hiddenTitleBar)
    }
}
