import Foundation
import UserNotifications

/// Sends one character notification after a short delay, for the developer preview.
@MainActor
protocol NotificationPreviewScheduling {
    func authorizationStatus() async -> WorkoutReminderAuthorizationStatus
    func requestAuthorization() async -> WorkoutReminderAuthorizationStatus
    /// Schedules the notification `delay` seconds from now and returns its request identifier.
    func schedule(_ content: CharacterNotificationContent, after delay: TimeInterval) async throws -> String
}

/// How a developer preview is addressed: the category, and payload, a real notification with this content would have.
struct NotificationPreviewDelivery: Equatable {
    let categoryIdentifier: String
    let userInfo: [String: String]

    /// A persona message about adaptive training gets the adaptive category and a made-up engagement trace, which
    /// matches no stored decision. It carries nothing about a prescription or workout. Other previews have no payload.
    static func make(for content: CharacterNotificationContent, traceID: UUID) -> NotificationPreviewDelivery {
        guard isAdaptive(content) else {
            return NotificationPreviewDelivery(categoryIdentifier: content.categoryIdentifier, userInfo: [:])
        }
        return NotificationPreviewDelivery(
            categoryIdentifier: NotificationCategory.adaptive,
            userInfo: PersonaNotificationRequest.traceUserInfo(
                traceID: traceID,
                observationKey: content.scenarioID + PersonaNotificationRequest.previewKeySuffix
            )
        )
    }

    /// The titles of the buttons a preview of this content offers.
    static func actionTitles(for content: CharacterNotificationContent) -> [String] {
        let category = isAdaptive(content) ? NotificationCategory.adaptive : content.categoryIdentifier
        return NotificationCategoryRegistrar.categories()
            .first { $0.identifier == category }?
            .actions.map(\.title) ?? []
    }

    /// Persona content is identified by its content key, which has the same prefix as its observation keys.
    private static func isAdaptive(_ content: CharacterNotificationContent) -> Bool {
        content.kind == .persona && PersonaNotificationRequest.isAdaptive(observationKey: content.scenarioID)
    }
}

/// The only adapter that sends developer preview notifications.
///
/// Previews use the same content, category and image as real notifications, so they look and behave the same.
/// Their identifiers use their own prefix, so reminder reconciliation never removes them.
@MainActor
final class UserNotificationPreviewScheduler: NotificationPreviewScheduling {
    static let identifierPrefix = "fixMyPosture.devPreview."

    private let center: UNUserNotificationCenter
    private let authorization: UserNotificationWorkoutReminderScheduler

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
        authorization = UserNotificationWorkoutReminderScheduler(center: center)
    }

    func authorizationStatus() async -> WorkoutReminderAuthorizationStatus {
        await authorization.authorizationStatus()
    }

    func requestAuthorization() async -> WorkoutReminderAuthorizationStatus {
        await authorization.requestAuthorization()
    }

    /// Everything about a preview notification except its image.
    static func notificationContent(
        for content: CharacterNotificationContent,
        traceID: UUID
    ) -> UNMutableNotificationContent {
        let delivery = NotificationPreviewDelivery.make(for: content, traceID: traceID)
        let notification = UNMutableNotificationContent()
        notification.title = content.title
        notification.body = content.body
        notification.sound = .default
        notification.categoryIdentifier = delivery.categoryIdentifier
        notification.userInfo = delivery.userInfo
        notification.threadIdentifier = identifierPrefix
        return notification
    }

    func schedule(_ content: CharacterNotificationContent, after delay: TimeInterval) async throws -> String {
        let notification = Self.notificationContent(for: content, traceID: UUID())
        if let assetName = content.artAssetName,
           let attachment = NotificationAttachmentFactory.makeAttachment(assetName: assetName) {
            notification.attachments = [attachment]
        }
        let identifier = Self.identifierPrefix + UUID().uuidString
        // A time-interval trigger must be greater than zero seconds.
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, delay), repeats: false)
        try await center.add(UNNotificationRequest(identifier: identifier, content: notification, trigger: trigger))
        return identifier
    }
}
