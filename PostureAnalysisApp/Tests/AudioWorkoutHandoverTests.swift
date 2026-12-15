import XCTest
@testable import PostureAnalysisApp

/// The wrapper that lets the director leave before the workout session configures and return after it deactivates.
@MainActor
final class AudioWorkoutHandoverTests: XCTestCase {
    func testFirstCallWaitsForTheDirectorAndLaterCallsReplayInOrder() {
        let owner = FakeAudioSession()
        let handover = FakeWorkoutHandover()
        let session = DirectedWorkoutAudioSession(owner: owner, handover: handover)

        session.configureBaseCategory()
        session.setRecordingEnabled(true)
        session.activateForListening { _ in }
        XCTAssertEqual(handover.log, ["prepare"])
        XCTAssertTrue(owner.calls.isEmpty, "nothing reaches the workout session before the engine has stopped")

        handover.finishPrepare()
        XCTAssertEqual(owner.calls, [.configureBaseCategory, .recordingEnabled(true), .activateForListening])
    }

    func testCallsAfterTheHandoverGoStraightThrough() {
        let owner = FakeAudioSession()
        let handover = FakeWorkoutHandover()
        handover.completesImmediately = true
        let session = DirectedWorkoutAudioSession(owner: owner, handover: handover)

        session.configureBaseCategory()
        session.beginDucking()
        session.endDucking()
        XCTAssertEqual(owner.calls, [.configureBaseCategory, .beginDucking, .endDucking])
        XCTAssertEqual(handover.log, ["prepare", "prepared"])
    }

    func testDeactivateTellsTheDirectorOnlyAfterTheSessionReleased() {
        let owner = FakeAudioSession()
        let handover = FakeWorkoutHandover()
        handover.completesImmediately = true
        let session = DirectedWorkoutAudioSession(owner: owner, handover: handover)

        session.configureBaseCategory()
        session.deactivate()
        XCTAssertEqual(owner.calls, [.configureBaseCategory, .deactivate])
        XCTAssertEqual(handover.log, ["prepare", "prepared", "end"])
    }

    func testDeactivateHeldDuringTheHandoverStillEndsIt() {
        let owner = FakeAudioSession()
        let handover = FakeWorkoutHandover()
        let session = DirectedWorkoutAudioSession(owner: owner, handover: handover)

        session.configureBaseCategory()
        session.deactivate()
        handover.finishPrepare()
        XCTAssertEqual(owner.calls, [.configureBaseCategory, .deactivate])
        // The held deactivate runs inside the handover completion, so "end" lands before the fake logs "prepared".
        XCTAssertEqual(handover.log, ["prepare", "end", "prepared"])
    }

    func testDeactivatingASessionThatNeverStartedNeedsNoHandover() {
        let owner = FakeAudioSession()
        let handover = FakeWorkoutHandover()
        let session = DirectedWorkoutAudioSession(owner: owner, handover: handover)

        session.deactivate()
        XCTAssertEqual(owner.calls, [.deactivate])
        XCTAssertTrue(handover.log.isEmpty)
    }

    func testTheDefaultDeactivateCompletionRunsAfterDeactivate() {
        let session = FakeAudioSession()
        var completed = false
        session.deactivate(completion: { completed = true })
        XCTAssertEqual(session.calls, [.deactivate])
        XCTAssertTrue(completed)
    }
}
