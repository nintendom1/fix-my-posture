#if DEBUG
import Foundation

/// The app's clock under the bridge: real time until `setNow` or a launch `now` freezes it.
@MainActor
final class AgentClock {
    private(set) var frozen: Date?

    init(frozen: Date? = nil) { self.frozen = frozen }

    func now() -> Date { frozen ?? Date() }
    func set(_ date: Date?) { frozen = date }
}

/// Stands in for UserNotifications under the sandbox: reports "denied", so nothing asks for permission, and drops
/// every request. It counts what it was asked, so a test can prove nothing real was scheduled.
@MainActor
final class AgentSilentReminderScheduler: WorkoutReminderScheduling {
    private(set) var droppedRequestCount = 0

    func authorizationStatus() async -> WorkoutReminderAuthorizationStatus { .denied }
    func requestAuthorization() async -> WorkoutReminderAuthorizationStatus { .denied }
    func replaceRequests(_ requests: [WorkoutReminderNotificationRequest]) async { droppedRequestCount += requests.count }
    func scheduleAcknowledgment(_ request: WorkoutAcknowledgmentRequest) async { droppedRequestCount += 1 }
    func replacePersonaRequests(_ requests: [PersonaNotificationRequest]) async { droppedRequestCount += requests.count }
    func addPersonaRequest(_ request: PersonaNotificationRequest) async { droppedRequestCount += 1 }
    func removeAllPersonaRequests() async {}
}

/// The same for the developer notification previews (Settings → notification preview and persona debug): it denies
/// authorization and schedules nothing, so a Send tap cannot reach UserNotifications.
@MainActor
final class AgentSilentPreviewScheduler: NotificationPreviewScheduling {
    private(set) var droppedRequestCount = 0

    func authorizationStatus() async -> WorkoutReminderAuthorizationStatus { .denied }
    func requestAuthorization() async -> WorkoutReminderAuthorizationStatus { .denied }
    func schedule(_ content: CharacterNotificationContent, after delay: TimeInterval) async throws -> String {
        droppedRequestCount += 1
        return "agent-sandbox.dropped"
    }
}

/// Where the bridge keeps its files and how the sandbox is set up.
struct AgentPaths: Equatable {
    /// `Library/Caches/agent`
    let root: URL

    var inbox: URL { root.appendingPathComponent("inbox", isDirectory: true) }
    var outbox: URL { root.appendingPathComponent("outbox", isDirectory: true) }
    var sandboxStore: URL { root.appendingPathComponent("sandbox", isDirectory: true) }
    /// Assessment photos of a sandbox run; inside `sandboxStore`, so a seeded reset removes them too.
    var sandboxImages: URL { sandboxStore.appendingPathComponent("AssessmentImages", isDirectory: true) }

    static let sandboxSuiteName = "com.nm2w3jmg55.PostureAnalysisApp.agent-sandbox"

    static var live: AgentPaths {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return AgentPaths(root: caches.appendingPathComponent("agent", isDirectory: true))
    }

    func createDirectories() throws {
        for directory in [inbox, outbox] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
    }
}

@MainActor
enum AgentSandbox {
    /// The environment configuration for a launch. Sandbox launches get their own store folder, preferences suite and
    /// a silent reminder scheduler; other launches keep the app's real locations.
    static func configuration(for config: AgentLaunchConfig, paths: AgentPaths, clock: AgentClock,
                              suiteName: String = AgentPaths.sandboxSuiteName) throws -> AppEnvironmentConfiguration {
        let clockSource: () -> Date = { clock.now() }
        guard config.sandbox else {
            return AppEnvironmentConfiguration(clock: clockSource, skipOpening: config.skipOpening)
        }
        if config.seed != nil { try resetSandbox(paths: paths, suiteName: suiteName) }
        try FileManager.default.createDirectory(at: paths.sandboxStore, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: paths.sandboxImages, withIntermediateDirectories: true)
        return AppEnvironmentConfiguration(storeDirectory: paths.sandboxStore, preferencesSuiteName: suiteName,
                                           clock: clockSource, reminderScheduler: AgentSilentReminderScheduler(),
                                           imagesDirectory: paths.sandboxImages,
                                           previewScheduler: AgentSilentPreviewScheduler(),
                                           skipOpening: config.skipOpening)
    }

    /// Empties only the sandbox folder and suite; it never touches the real store.
    static func resetSandbox(paths: AgentPaths, suiteName: String) throws {
        precondition(paths.sandboxStore.lastPathComponent == "sandbox", "refusing to reset a non-sandbox folder")
        if FileManager.default.fileExists(atPath: paths.sandboxStore.path) {
            try FileManager.default.removeItem(at: paths.sandboxStore)
        }
        UserDefaults().removePersistentDomain(forName: suiteName)
    }
}
#endif
