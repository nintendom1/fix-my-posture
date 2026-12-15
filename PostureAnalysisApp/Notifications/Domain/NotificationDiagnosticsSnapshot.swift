import Foundation

/// What iOS currently holds for this app's notifications, plus the notification code's own recent log.
/// Shown on the developer preview page and written to a file so it can be read off a connected iPhone.
/// Notification payloads (`userInfo`) are never copied into it.
struct NotificationDiagnosticsSnapshot: Equatable {
    /// A notification's category and the buttons iOS has registered for it.
    struct Category: Equatable {
        /// Empty when the notification names no category.
        let identifier: String
        /// Button titles, or nil when iOS has no category registered under the identifier.
        let actionTitles: [String]?

        var summary: String {
            guard !identifier.isEmpty else { return "no category" }
            guard let actionTitles else { return "category \(identifier) (not registered)" }
            let actions = actionTitles.isEmpty ? "none" : actionTitles.joined(separator: ", ")
            return "category \(identifier) · actions: \(actions)"
        }
    }

    struct Pending: Equatable {
        let identifier: String
        let title: String
        let body: String
        /// When iOS will deliver it, or nil when it has no upcoming date.
        let fireDate: Date?
        let category: Category
    }

    struct Delivered: Equatable {
        let identifier: String
        let title: String
        let body: String
        let date: Date
        let category: Category
    }

    /// One line per notification setting, such as "Lock Screen: enabled".
    let settings: [String]
    let pending: [Pending]
    let delivered: [Delivered]
    /// The newest lines of the event log, oldest first.
    let recentEvents: [String]
    let generatedAt: Date

    /// Pending requests that carry the character's reminders, in delivery order.
    var pendingReminders: [Pending] {
        pending.filter { $0.identifier.hasPrefix(WorkoutReminderScheduleBuilder.identifierPrefix) }
    }

    /// The whole snapshot as plain text.
    var report: String {
        var lines = ["Notification diagnostics at \(generatedAt.eventLogDescription)", "", "Settings:"]
        lines += settings.map { "  \($0)" }
        lines += ["", "Pending (\(pending.count)), soonest first:"]
        lines += pending.map {
            "  \($0.fireDate?.eventLogDescription ?? "no date") | \($0.identifier) | \($0.title) | \($0.body)"
                + " | \($0.category.summary)"
        }
        lines += ["", "Delivered and still in Notification Center (\(delivered.count)):"]
        lines += delivered.map {
            "  \($0.date.eventLogDescription) | \($0.identifier) | \($0.title) | \($0.body) | \($0.category.summary)"
        }
        lines += ["", "Recent events (\(recentEvents.count)):"]
        lines += recentEvents.map { "  \($0)" }
        return lines.joined(separator: "\n") + "\n"
    }
}
