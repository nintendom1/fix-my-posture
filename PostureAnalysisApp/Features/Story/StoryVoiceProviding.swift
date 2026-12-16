import Foundation
import StoryProgress

/// Where notifications read how the companion may speak on a given day.
@MainActor
protocol StoryVoiceProviding: AnyObject {
    func voiceSnapshot(on date: Date) -> StoryVoiceSnapshot
}
