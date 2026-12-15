//
//  PostureAnalysisApp.swift
//  PostureAnalysisApp
//

import SwiftUI

@main
@MainActor
struct PostureAnalysisApp: App {
    @UIApplicationDelegateAdaptor(WorkoutReminderAppDelegate.self) private var reminderAppDelegate
    @State private var appEnvironment: AppEnvironment

    init() {
        TabBarAppearance.configure()
        let environment: AppEnvironment
        #if DEBUG
        environment = AgentBridge.startIfRequested() ?? AppEnvironment()
        #else
        environment = AppEnvironment()
        #endif
        _appEnvironment = State(initialValue: environment)
    }

    var body: some Scene {
        WindowGroup {
            rootContent
            #if DEBUG
                .modifier(AgentOverridesModifier())
            #endif
        }
    }

    @ViewBuilder
    private var rootContent: some View {
        if appEnvironment.modelContainer != nil {
            AppShellView(environment: appEnvironment)
        } else {
            PersistenceUnavailableView(message: appEnvironment.persistenceError ?? "The local database is unavailable.")
        }
    }
}

private struct PersistenceUnavailableView: View {
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.largeTitle)
            Text("Local Data Unavailable")
                .font(.headline)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
    }
}
