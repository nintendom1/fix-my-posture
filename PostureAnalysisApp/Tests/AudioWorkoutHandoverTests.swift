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

    func testTheReturnHandoverSurvivesReleasingTheWrapperBeforeDeactivationFinishes() {
        let owner = FakeAudioSession()
        owner.defersDeactivation = true
        let handover = FakeWorkoutHandover()
        handover.completesImmediately = true
        var session: DirectedWorkoutAudioSession? = DirectedWorkoutAudioSession(owner: owner, handover: handover)
        weak var released = session

        session?.configureBaseCategory()
        session?.deactivate()
        session = nil
        XCTAssertNil(released, "the wrapper itself must not be kept alive by the pending deactivation")
        XCTAssertFalse(handover.log.contains("end"))

        owner.completePendingDeactivation()
        owner.completePendingDeactivation()
        XCTAssertEqual(handover.log.filter { $0 == "end" }.count, 1)
    }

    func testTheReturnHandoverSurvivesReleasingTheWrapperDuringTheHandover() {
        let owner = FakeAudioSession()
        let handover = FakeWorkoutHandover()
        var session: DirectedWorkoutAudioSession? = DirectedWorkoutAudioSession(owner: owner, handover: handover)

        session?.configureBaseCategory()
        session?.deactivate()
        session = nil
        handover.finishPrepare()
        XCTAssertEqual(handover.log.filter { $0 == "end" }.count, 1)
    }

    func testDeactivatingASessionThatNeverStartedNeedsNoHandover() {
        let owner = FakeAudioSession()
        let handover = FakeWorkoutHandover()
        let session = DirectedWorkoutAudioSession(owner: owner, handover: handover)

        session.deactivate()
        XCTAssertEqual(owner.calls, [.deactivate])
        XCTAssertTrue(handover.log.isEmpty)
    }

    /// Closing a workout tears the model down twice: from the close button and again when the screen disappears.
    func testASecondTeardownAfterTheHandBackNeitherTakesTheAudioAgainNorReleasesIt() {
        let owner = FakeAudioSession()
        let handover = FakeWorkoutHandover()
        handover.completesImmediately = true
        let session = DirectedWorkoutAudioSession(owner: owner, handover: handover)

        session.configureBaseCategory()
        session.deactivate()
        let calls = owner.calls
        var completed = false
        session.stopListening()
        session.endDucking()
        session.setRecordingEnabled(false)
        session.deactivate(completion: { completed = true })

        XCTAssertEqual(handover.log, ["prepare", "prepared", "end"])
        XCTAssertEqual(owner.calls, calls, "the ambient session belongs to the director again")
        XCTAssertTrue(completed)
    }

    /// The second teardown can arrive while the first release is still under way.
    func testASecondTeardownWhileTheReleaseIsPendingWaitsForItAndReleasesOnce() {
        let owner = FakeAudioSession()
        owner.defersDeactivation = true
        let handover = FakeWorkoutHandover()
        handover.completesImmediately = true
        let session = DirectedWorkoutAudioSession(owner: owner, handover: handover)

        session.configureBaseCategory()
        session.deactivate()
        var completed = false
        session.stopListening()
        session.endDucking()
        session.deactivate(completion: { completed = true })
        XCTAssertEqual(owner.calls, [.configureBaseCategory, .deactivate])
        XCTAssertFalse(completed, "the session has not released yet")

        owner.completePendingDeactivation()
        XCTAssertTrue(completed)
        XCTAssertEqual(owner.calls, [.configureBaseCategory, .deactivate])
        XCTAssertEqual(handover.log, ["prepare", "prepared", "end"])
    }

    func testAStartingCallAfterTheHandBackHandsOverAgain() {
        let owner = FakeAudioSession()
        let handover = FakeWorkoutHandover()
        handover.completesImmediately = true
        let session = DirectedWorkoutAudioSession(owner: owner, handover: handover)

        session.configureBaseCategory()
        session.deactivate()
        session.configureBaseCategory()
        session.deactivate()

        XCTAssertEqual(handover.log, ["prepare", "prepared", "end", "prepare", "prepared", "end"])
    }

    func testTheDefaultDeactivateCompletionRunsAfterDeactivate() {
        let session = FakeAudioSession()
        var completed = false
        session.deactivate(completion: { completed = true })
        XCTAssertEqual(session.calls, [.deactivate])
        XCTAssertTrue(completed)
    }
}
