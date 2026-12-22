import SwiftUI
import UIKit

/// What VoiceOver says for the player's controls. A line is read as its `StoryLine.spokenText`.
enum StoryAccessibility {
    static let close = HomeAccessibility.closeStory
    static let history = "History"
    static let back = "Back"
    static let skip = "Skip"
    static let continueHint = "Double tap to continue"
    /// On a laptop's flat half. VoiceOver skips it: the dialogue panel is the one way to advance.
    static let tapToContinue = "Tap to continue"

    static func auto(isOn: Bool) -> String { isOn ? "Auto-advance on" : "Auto-advance off" }
    static func speed(_ speed: StoryTextSpeed) -> String { "Text speed: \(speed.title)" }
}

/// How lines reach VoiceOver. Tests replace it to record what is said.
struct StoryVoiceOver {
    var isRunning: () -> Bool = { UIAccessibility.isVoiceOverRunning }
    var announce: (String) -> Void = { AccessibilityNotification.Announcement($0).post() }
}
