import Foundation
import UserNotifications

/// Says whether a reminder really reached the user, so "done after a reminder" is only said when one did.
@MainActor
protocol DeliveredReminderReading {
    func hasDeliveredReminder(on day: Date, calendar: Calendar) async -> Bool
}

/// Never claims a delivery: the default where reminders are not scheduled with iOS.
struct NoDeliveredReminders: DeliveredReminderReading {
    func hasDeliveredReminder(on day: Date, calendar: Calendar) async -> Bool { false }
}

/// Reads Notification Center. A reminder the user already cleared is not there, which only means the acknowledgment
/// is the plain one.
struct UserNotificationDeliveredReminders: DeliveredReminderReading {
    func hasDeliveredReminder(on day: Date, calendar: Calendar) async -> Bool {
        await UNUserNotificationCenter.current().deliveredNotifications().contains {
            $0.request.identifier.hasPrefix(WorkoutReminderScheduleBuilder.identifierPrefix)
                && calendar.isDate($0.date, inSameDayAs: day)
        }
    }
}
