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
    /// Set only by a DEBUG test-bridge launch that could not start; the app then shows an error and opens no data.
    @State private var launchFailure: String?

    init() {
        TabBarAppearance.configure()
        let environment: AppEnvironment
        let failure: String?
        #if DEBUG
        switch AgentBridge.startIfRequested() {
        case .disabled:
            environment = AppEnvironment()
            failure = nil
        case .started(let started):
            environment = started
            failure = nil
        case .failed(let message):
            // Never fall back to the real store: an empty in-memory environment sits behind the error screen.
            environment = AppEnvironment(inMemory: true)
            failure = message
        }
        #else
        environment = AppEnvironment()
        failure = nil
        #endif
        _appEnvironment = State(initialValue: environment)
        _launchFailure = State(initialValue: failure)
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
        if let launchFailure {
            PersistenceUnavailableView(title: "Launch Stopped", message: launchFailure)
        } else if appEnvironment.modelContainer != nil {
            AppShellView(environment: appEnvironment)
        } else {
            PersistenceUnavailableView(message: appEnvironment.persistenceError ?? "The local database is unavailable.")
        }
    }
}

private struct PersistenceUnavailableView: View {
    var title = "Local Data Unavailable"
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.largeTitle)
            Text(title)
                .font(.headline)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
    }
}
