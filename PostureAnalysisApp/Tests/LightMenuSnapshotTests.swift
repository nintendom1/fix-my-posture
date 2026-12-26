import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// Renders the reskinned Progress and Posture screens at three text sizes. Each test writes PNGs under
/// `build/agents/p08/snapshots` for a visual check.
final class LightMenuSnapshotTests: XCTestCase {
    private static let sizes: [(name: String, value: DynamicTypeSize)] = [
        ("large", .large), ("xxxl", .xxxLarge), ("ax3", .accessibility3)
    ]
    private static let tall = CGSize(width: 393, height: 1500)

    override func setUpWithError() throws {
        try skipUnlessPicturesRequested()
    }

    @MainActor
    func testProgress() throws {
        let viewModel = ProgressViewModel(
            workoutHistory: FixtureWorkoutHistoryRepository(records: ProgressHistoryFixtures.records),
            assessments: FixtureAssessmentRepository(assessments: ProgressHistoryFixtures.assessments),
            router: nil,
            now: { FixedClock.date },
            calendar: FixedClock.calendar,
            showsChartPlaceholders: true
        )
        viewModel.storyArchive = ArchiveStub()
        viewModel.send(.appeared)
        try render("progress", ProgressScreen(viewModel: viewModel))
    }

    @MainActor
    func testHistory() throws {
        try render("history", HistoryScreen(viewModel: historyViewModel(ProgressHistoryFixtures.records)))
        try render("history-empty", HistoryScreen(viewModel: historyViewModel([])))
    }

    @MainActor
    func testWorkoutDetail() throws {
        let viewModel = historyViewModel(ProgressHistoryFixtures.records)
        try render("detail", NavigationStack {
            HistoryWorkoutDetailScreen(record: ProgressHistoryFixtures.records[0], viewModel: viewModel)
        })
    }

    @MainActor
    func testPosture() throws {
        let rows = [
            PostureHomeAssessmentRow(id: UUID(), dateLabel: "Oct 10, 2026", viewLabel: "Front view", isBaseline: false),
            PostureHomeAssessmentRow(id: UUID(), dateLabel: "Sep 2, 2026", viewLabel: "Front view", isBaseline: true)
        ]
        var state = PostureHomeState(assessments: rows)
        state.showsPersonaIntro = true
        state.errorMessage = "The assessment could not be deleted."
        try render("posture", PostureHomeScreen(state: state, send: { _ in }))
        try render("posture-empty", PostureHomeScreen(state: PostureHomeState(assessments: []), send: { _ in }))
        try render("posture-history", PostureHistoryScreen(state: PostureHomeState(assessments: rows), send: { _ in }))
        try render("posture-history-empty",
                   PostureHistoryScreen(state: PostureHomeState(assessments: []), send: { _ in }))
    }

    @MainActor
    func testAssessmentAndPhotoFlow() throws {
        try render("assessment", AssessmentFixtures.designTabView())
        try render("photo-source", NavigationStack { PhotoAssessmentFlowScreen() })
    }

    @MainActor
    func testReportControlsAndDiagnostics() throws {
        let pose = BodyPose(
            landmarks: [
                .leftShoulder: Landmark(type: .leftShoulder, normalizedLocation: CGPoint(x: 0.3, y: 0.7),
                                        imageLocation: CGPoint(x: 180, y: 360), confidence: 0.95),
                .rightShoulder: Landmark(type: .rightShoulder, normalizedLocation: CGPoint(x: 0.7, y: 0.71),
                                         imageLocation: CGPoint(x: 420, y: 348), confidence: 0.95)
            ],
            imageWidth: 600, imageHeight: 1200
        )
        let measurement = PostureMeasurement(id: .shoulderLineAngle, name: "Shoulder Line Angle", value: 1.8, unit: "°",
                                             landmarksUsed: [.leftShoulder, .rightShoulder], confidence: 0.95,
                                             explanation: "Geometric observation.")
        let assessment = PostureAssessment(imageRelativePath: "fixture.jpg", view: .front, pose: pose,
                                           measurements: [measurement])
        let report = ScrollView {
            VStack(spacing: 16) {
                PostureReportView(image: nil, pose: pose, view: .front, measurements: [measurement])
                PostureMeasurementCard(
                    measurement: measurement,
                    feedback: MeasurementFeedbackEvaluator().feedback(
                        for: measurement, view: .front,
                        profile: DefaultPostureReferenceProvider().profile(for: .front)),
                    explanation: "Geometric observation.",
                    glass: true
                )
                .padding(.horizontal)
            }
        }
        .lightMenuScreen()
        try render("report", report)
        try render("diagnostics", DeveloperDebugView(assessment: assessment, processingDuration: 0.1))
        let image = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 1200)).image { context in
            context.cgContext.setFillColor(UIColor.darkGray.cgColor)
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 600, height: 1200))
        }
        try render("landmarks", LandmarkEditingView(pose: .constant(pose), image: image,
                                                    onSave: { _ in }, onCancel: {}))
    }

    @MainActor
    private func historyViewModel(_ records: [WorkoutRecord]) -> HistoryViewModel {
        let viewModel = HistoryViewModel(
            repository: FixtureWorkoutHistoryRepository(records: records),
            exerciseCatalog: LiveExerciseCatalog(),
            now: { FixedClock.date },
            calendar: FixedClock.calendar
        )
        viewModel.refresh()
        return viewModel
    }

    @MainActor
    private func render<Content: View>(_ name: String, _ content: Content) throws {
        let directory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("build/agents/p08/snapshots", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for size in Self.sizes {
            let result = try SnapshotHost.render(content, frameId: "\(name)-\(size.name)", size: Self.tall,
                                                 dynamicTypeSize: size.value, colorScheme: .light)
            let data = try XCTUnwrap(result.image.pngData())
            try data.write(to: directory.appendingPathComponent("\(name)-\(size.name).png"), options: .atomic)
        }
    }
}

@MainActor
private final class ArchiveStub: StoryArchiveProviding {
    func storyArchive() -> ProgressStoryState {
        ProgressStoryState(
            weeks: [.init(id: 1, title: "Week of Oct 5", detail: "5 of 7 days · A")],
            scenes: [.init(id: "daily", title: "An ordinary day")]
        )
    }
}
