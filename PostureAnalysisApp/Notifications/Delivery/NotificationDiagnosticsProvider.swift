import Foundation
import UserNotifications

/// Reads what iOS holds for this app's notifications.
@MainActor
protocol NotificationDiagnosticsProviding {
    func snapshot() async -> NotificationDiagnosticsSnapshot
}

/// The only adapter that reads pending and delivered notifications and the notification settings.
@MainActor
final class UserNotificationDiagnosticsProvider: NotificationDiagnosticsProviding {
    private let center: UNUserNotificationCenter
    private let eventLog: FileNotificationEventLog
    private let now: () -> Date

    init(
        center: UNUserNotificationCenter = .current(),
        eventLog: FileNotificationEventLog,
        now: @escaping () -> Date = Date.init
    ) {
        self.center = center
        self.eventLog = eventLog
        self.now = now
    }

    func snapshot() async -> NotificationDiagnosticsSnapshot {
        let settings = await center.notificationSettings()
        let pending = await center.pendingNotificationRequests()
        let delivered = await center.deliveredNotifications()
        let categories = await center.notificationCategories()
        let pendingSummaries = pending.map { Self.pendingSummary($0, registered: categories) }
            .sorted { ($0.fireDate ?? .distantFuture) < ($1.fireDate ?? .distantFuture) }
        let deliveredSummaries = delivered
            .map { Self.deliveredSummary($0.request, date: $0.date, registered: categories) }
            .sorted { $0.date > $1.date }
        return NotificationDiagnosticsSnapshot(
            settings: Self.settingLines(settings),
            pending: pendingSummaries,
            delivered: deliveredSummaries,
            recentEvents: eventLog.recentLines(40),
            generatedAt: now()
        )
    }

    /// Copies the visible text and category of a queued request, never its payload.
    static func pendingSummary(
        _ request: UNNotificationRequest,
        registered: Set<UNNotificationCategory>
    ) -> NotificationDiagnosticsSnapshot.Pending {
        NotificationDiagnosticsSnapshot.Pending(
            identifier: request.identifier,
            title: request.content.title,
            body: request.content.body,
            fireDate: (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
                ?? (request.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate(),
            category: category(of: request, registered: registered)
        )
    }

    /// The same for a request iOS has already delivered.
    static func deliveredSummary(
        _ request: UNNotificationRequest,
        date: Date,
        registered: Set<UNNotificationCategory>
    ) -> NotificationDiagnosticsSnapshot.Delivered {
        NotificationDiagnosticsSnapshot.Delivered(
            identifier: request.identifier,
            title: request.content.title,
            body: request.content.body,
            date: date,
            category: category(of: request, registered: registered)
        )
    }

    private static func category(
        of request: UNNotificationRequest,
        registered: Set<UNNotificationCategory>
    ) -> NotificationDiagnosticsSnapshot.Category {
        let identifier = request.content.categoryIdentifier
        return NotificationDiagnosticsSnapshot.Category(
            identifier: identifier,
            actionTitles: registered.first { $0.identifier == identifier }?.actions.map(\.title)
        )
    }

    private static func settingLines(_ settings: UNNotificationSettings) -> [String] {
        [
            "Permission: \(authorization(settings.authorizationStatus))",
            "Alerts: \(setting(settings.alertSetting))",
            "Lock Screen: \(setting(settings.lockScreenSetting))",
            "Notification Center: \(setting(settings.notificationCenterSetting))",
            "Sounds: \(setting(settings.soundSetting))",
            "Scheduled Summary: \(setting(settings.scheduledDeliverySetting))",
            "Alert style: \(alertStyle(settings.alertStyle))"
        ]
    }

    private static func authorization(_ status: UNAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: "not asked yet"
        case .denied: "denied"
        case .authorized: "authorized"
        case .provisional: "provisional"
        case .ephemeral: "ephemeral"
        @unknown default: "unknown"
        }
    }

    private static func setting(_ setting: UNNotificationSetting) -> String {
        switch setting {
        case .notSupported: "not supported"
        case .disabled: "disabled"
        case .enabled: "enabled"
        @unknown default: "unknown"
        }
    }

    private static func alertStyle(_ style: UNAlertStyle) -> String {
        switch style {
        case .none: "none"
        case .banner: "banner"
        case .alert: "alert"
        @unknown default: "unknown"
        }
    }
}
