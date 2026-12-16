import Foundation
import Observation

@MainActor
@Observable
final class ProgressViewModel {
    private(set) var state: ProgressState
    /// The story's past weeks and seen scenes; nil shows no story section.
    @ObservationIgnored var storyArchive: (any StoryArchiveProviding)?

    private let workoutHistory: (any WorkoutHistoryRepository)?
    private let assessments: (any AssessmentRepository)?
    private let router: AppRouter?
    private let now: () -> Date
    private let calendar: Calendar
    private let showsChartPlaceholders: Bool

    init(
        workoutHistory: (any WorkoutHistoryRepository)?,
        assessments: (any AssessmentRepository)?,
        router: AppRouter?,
        now: @escaping () -> Date = Date.init,
        calendar: Calendar = .current,
        showsChartPlaceholders: Bool = false
    ) {
        self.workoutHistory = workoutHistory
        self.assessments = assessments
        self.router = router
        self.now = now
        self.calendar = calendar
        self.showsChartPlaceholders = showsChartPlaceholders
        state = ProgressState(
            weeklyStats: WeeklyStats(records: [], now: now(), calendar: calendar),
            postureAssessmentCount: 0,
            latestAssessmentDate: nil,
            showsChartPlaceholders: showsChartPlaceholders
        )
        refresh()
    }

    func send(_ intent: ProgressIntent) {
        switch intent {
        case .appeared:
            refresh()
        case .openHistory:
            router?.open(.history)
        case .openPosture:
            router?.select(.posture)
        case .replayScene(let id):
            router?.openStory(request: .replay(id))
        case .replayRating(let week):
            router?.openStory(request: .rating(week))
        case .storyChanged:
            state.story = storyArchive?.storyArchive() ?? ProgressStoryState()
        }
    }

    private func refresh() {
        let currentDate = now()
        let records = (try? workoutHistory?.list()) ?? []
        let postureRecords = (try? assessments?.list()) ?? []
        state = ProgressState(
            weeklyStats: WeeklyStats(records: records, now: currentDate, calendar: calendar),
            postureAssessmentCount: postureRecords.count,
            latestAssessmentDate: postureRecords.max(by: { $0.date < $1.date })?.date,
            showsChartPlaceholders: showsChartPlaceholders
        )
        state.story = storyArchive?.storyArchive() ?? ProgressStoryState()
    }
}
