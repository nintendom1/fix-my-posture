import UserNotifications

/// Registers the character notification categories. Only the persona categories ask iOS to report dismissals
/// (`customDismissAction`), so engagement cooling can see them; reminders and acknowledgments keep default behavior.
/// The adaptive category also offers a foreground action that opens Today's Session on the Train tab.
enum NotificationCategoryRegistrar {
    static func categories() -> Set<UNNotificationCategory> {
        [
            UNNotificationCategory(identifier: NotificationCategory.nudge, actions: [], intentIdentifiers: []),
            UNNotificationCategory(identifier: NotificationCategory.acknowledgment, actions: [], intentIdentifiers: []),
            UNNotificationCategory(
                identifier: NotificationCategory.persona,
                actions: [],
                intentIdentifiers: [],
                options: [.customDismissAction]
            ),
            UNNotificationCategory(
                identifier: NotificationCategory.adaptive,
                actions: [
                    UNNotificationAction(
                        identifier: NotificationAction.openTodaySession,
                        title: NotificationAction.openTodaySessionTitle,
                        options: [.foreground]
                    ),
                ],
                intentIdentifiers: [],
                options: [.customDismissAction]
            ),
        ]
    }

    static func register(center: UNUserNotificationCenter = .current()) {
        center.setNotificationCategories(categories())
    }
}
