import Foundation
import StoryProgress
@testable import PostureAnalysisApp

/// A story voice the test sets, per delivery date.
@MainActor
final class FakeStoryVoice: StoryVoiceProviding {
    var voice: (Date) -> StoryVoiceSnapshot
    private(set) var requestedDates: [Date] = []

    nonisolated init(_ voice: @escaping (Date) -> StoryVoiceSnapshot) {
        self.voice = voice
    }

    nonisolated convenience init(_ snapshot: StoryVoiceSnapshot) {
        self.init { _ in snapshot }
    }

    func voiceSnapshot(on date: Date) -> StoryVoiceSnapshot {
        requestedDates.append(date)
        return voice(date)
    }

    /// Met, with everything inside her memory.
    nonisolated static func thisWeek() -> FakeStoryVoice {
        FakeStoryVoice(snapshot(.thisWeek))
    }

    nonisolated static func snapshot(
        _ stage: StoryVoiceStage, from start: String? = "0000-01-01", to end: String? = "9999-12-31",
        notToday: Bool = false
    ) -> StoryVoiceSnapshot {
        StoryVoiceSnapshot(
            stage: stage, windowStartDayKey: start, windowEndDayKey: end, isNotTodayDay: notToday
        )
    }
}
