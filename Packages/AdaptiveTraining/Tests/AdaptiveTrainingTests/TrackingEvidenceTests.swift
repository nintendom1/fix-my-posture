import Foundation
import XCTest
@testable import AdaptiveTraining

/// Supplemental tracking evidence (#115): off by default, never lowers capacity, never overrides the user.
final class TrackingEvidenceTests: XCTestCase {
    private let poor = TrackingEvidence(status: .reliable, trackedReps: 0, rangeOfMotion: 0.1, tempoConsistency: 0.1,
                                        setupConfidence: 0.9)
    private let good = TrackingEvidence(status: .reliable, trackedReps: 3, rangeOfMotion: 0.95, tempoConsistency: 0.9,
                                        setupConfidence: 0.9)

    private var enabled: PolicyParameters {
        var parameters = PolicyParameters.standard
        parameters.usesTrackingEvidence = true
        return parameters
    }

    private var allEvidence: [TrackingEvidence] {
        [poor, good, .unavailable, TrackingEvidence(status: .failed, trackedReps: 0),
         TrackingEvidence(status: .lowConfidence, trackedReps: 1)]
    }

    // MARK: - Values

    func testMeasuresClampAndNonFiniteMeasuresAreNotMeasured() {
        let clamped = TrackingEvidence(status: .reliable, trackedReps: -2, rangeOfMotion: 1.5, tempoConsistency: -1,
                                       setupConfidence: .nan)

        XCTAssertEqual(clamped.trackedReps, 0)
        XCTAssertEqual(clamped.rangeOfMotion, 1)
        XCTAssertEqual(clamped.tempoConsistency, 0)
        XCTAssertNil(clamped.setupConfidence)
        XCTAssertNil(TrackingEvidence(status: .reliable, rangeOfMotion: .infinity).rangeOfMotion)
    }

    func testOnlyReliableEvidenceCarriesMeasures() {
        for status in [TrackingEvidenceStatus.lowConfidence, .failed, .unavailable] {
            let evidence = TrackingEvidence(status: status, trackedReps: 2, rangeOfMotion: 0.1, tempoConsistency: 0.1,
                                            setupConfidence: 0.9)
            XCTAssertNil(evidence.rangeOfMotion, status.rawValue)
            XCTAssertNil(evidence.tempoConsistency, status.rawValue)
            XCTAssertNil(evidence.setupConfidence, status.rawValue)
            XCTAssertEqual(evidence.trackedReps, status == .unavailable ? nil : 2, status.rawValue)
        }
    }

    func testAssessmentThresholds() {
        XCTAssertEqual(assess(rom: 0.49), .suggestsFormCheck)
        XCTAssertEqual(assess(rom: 0.5), .noContribution)
        XCTAssertEqual(assess(rom: 0.79), .noContribution)
        XCTAssertEqual(assess(rom: 0.8), .corroborates)
        XCTAssertEqual(assess(rom: 0.9, tempo: 0.49), .suggestsFormCheck)
        XCTAssertEqual(assess(rom: 0.9, tempo: 0.7), .noContribution)
        XCTAssertEqual(assess(rom: 0.1, setup: 0.49), .noContribution)
        XCTAssertEqual(assess(rom: 0.1, setup: 0.5), .suggestsFormCheck)
        XCTAssertEqual(assess(rom: nil), .noContribution, "A count alone says nothing about form.")
    }

    // MARK: - Off by default

    func testTrackingEvidenceIsOffByDefault() {
        XCTAssertNil(PolicyParameters.standard.usesTrackingEvidence)
        XCTAssertFalse(PolicyParameters.standard.readsTrackingEvidence)
    }

    func testWithTheFlagOffAnyEvidenceReplaysExactlyLikeNone() {
        var explicitlyOff = PolicyParameters.standard
        explicitlyOff.usesTrackingEvidence = false
        for effort in EffortFeedback.allCases {
            let expected = Fixtures.profile(history(effort: effort, tracking: nil))
            for tracking in allEvidence {
                let facts = history(effort: effort, tracking: tracking)
                XCTAssertEqual(Fixtures.profile(facts), expected, "\(effort) \(tracking)")
                XCTAssertEqual(Fixtures.profile(facts, parameters: explicitlyOff), expected, "\(effort) \(tracking)")
            }
        }
    }

    func testWithTheFlagOnMissingEvidenceReplaysLikeTheDefault() {
        for effort in EffortFeedback.allCases {
            let facts = history(effort: effort, tracking: nil)
            XCTAssertEqual(Fixtures.profile(facts, parameters: enabled), Fixtures.profile(facts), effort.rawValue)
        }
    }

    // MARK: - Bad tracking

    func testFailedLowConfidenceAndUnavailableTrackingContributeNothing() {
        let bad = [TrackingEvidence(status: .failed, trackedReps: 0, rangeOfMotion: 0),
                   TrackingEvidence(status: .lowConfidence, trackedReps: 0, rangeOfMotion: 0),
                   TrackingEvidence.unavailable]
        for effort in EffortFeedback.allCases {
            let expected = Fixtures.profile(history(effort: effort, tracking: nil))
            for tracking in bad {
                XCTAssertEqual(Fixtures.profile(history(effort: effort, tracking: tracking), parameters: enabled),
                               expected, "\(effort) \(tracking.status)")
            }
        }
    }

    func testBadTrackingNeverLowersCapacityOrMovesEasier() throws {
        let facts = AdaptiveFacts(evidence: [
            item(id: 2, day: 1, effort: .easy, tracking: TrackingEvidence(status: .failed, trackedReps: 0),
                 tracker: TrackerObservation(status: .lost, observed: .reps(0))),
            item(id: 3, day: 2, effort: .easy, tracking: TrackingEvidence(status: .lowConfidence, trackedReps: 0),
                 tracker: TrackerObservation(status: .lowConfidence, observed: .reps(0)))
        ], calibrations: [Fixtures.calibration()])

        let profile = Fixtures.profile(facts, parameters: enabled)

        XCTAssertEqual(try XCTUnwrap(profile.state(.push)).current, RungDose(variant: Fixtures.wall, dose: .reps(4)),
                       "Two Easy days still add a rep.")
        XCTAssertFalse(profile.transitions.contains { [.decreaseDose, .easierVariant].contains($0.kind) })
    }

    func testEvidenceIsIgnoredWhenTheRecordedTrackerDidNotFollowTheItem() {
        for status in [TrackerStatus.lost, .lowConfidence, .notTracked] {
            let facts = AdaptiveFacts(evidence: [item(id: 2, effort: .okay, tracking: poor,
                                                      tracker: TrackerObservation(status: status))],
                                      calibrations: [Fixtures.calibration()])
            XCTAssertEqual(Fixtures.profile(facts, parameters: enabled), Fixtures.profile(facts), status.rawValue)
        }
    }

    // MARK: - Reliable evidence

    func testPoorFormLowersConfidenceAndSuggestsACheckWithoutChangingTheDecision() throws {
        let facts = AdaptiveFacts(evidence: [item(id: 2, effort: .okay, tracking: poor)],
                                  calibrations: [Fixtures.calibration()])
        let without = Fixtures.profile(facts)
        let with = Fixtures.profile(facts, parameters: enabled)

        let before = try XCTUnwrap(Fixtures.lastTransition(without, factID: Fixtures.id(2)))
        let after = try XCTUnwrap(Fixtures.lastTransition(with, factID: Fixtures.id(2)))
        XCTAssertEqual(after.kind, before.kind)
        XCTAssertEqual(after.to, before.to)
        XCTAssertEqual(after.rationale.codes, before.rationale.codes + [.formRecheckSuggested])
        XCTAssertEqual(before.confidence, .high)
        XCTAssertEqual(after.confidence, .medium)
        XCTAssertTrue(after.rationale.summary.hasSuffix("A quick form check may help."))
    }

    func testGoodFormRaisesConfidenceAfterTimeAway() throws {
        // The first rating after an absence holds at medium confidence, which leaves room to raise it.
        let facts = AdaptiveFacts(evidence: [item(id: 2, day: 1, effort: .okay, tracking: nil),
                                             item(id: 3, day: 30, effort: .okay, tracking: good)],
                                  calibrations: [Fixtures.calibration()])

        let before = try XCTUnwrap(Fixtures.lastTransition(Fixtures.profile(facts), factID: Fixtures.id(3)))
        let after = try XCTUnwrap(Fixtures.lastTransition(Fixtures.profile(facts, parameters: enabled),
                                                          factID: Fixtures.id(3)))

        XCTAssertEqual(before.confidence, .medium)
        XCTAssertEqual(after.confidence, .high)
        XCTAssertEqual(after.to, before.to)
        XCTAssertEqual(after.rationale.codes, before.rationale.codes + [.trackingCorroborated])
    }

    func testReliableEvidenceNeverChangesAPrescriptionOrADecision() {
        for effort in EffortFeedback.allCases {
            let without = Fixtures.profile(history(effort: effort, tracking: nil))
            for tracking in [poor, good] {
                let with = Fixtures.profile(history(effort: effort, tracking: tracking), parameters: enabled)
                XCTAssertEqual(with.states.map(\.current), without.states.map(\.current), effort.rawValue)
                XCTAssertEqual(with.states.map(\.easyStreak), without.states.map(\.easyStreak), effort.rawValue)
                XCTAssertEqual(with.states.map(\.harderSampleDue), without.states.map(\.harderSampleDue))
                XCTAssertEqual(with.transitions.map(\.kind), without.transitions.map(\.kind), effort.rawValue)
                XCTAssertEqual(with.transitions.map(\.to), without.transitions.map(\.to), effort.rawValue)
            }
        }
    }

    func testTooHardIsLeftExactlyAsTheUserRatedIt() {
        for tracking in [poor, good] {
            XCTAssertEqual(Fixtures.profile(history(effort: .tooHard, tracking: tracking), parameters: enabled),
                           Fixtures.profile(history(effort: .tooHard, tracking: nil)))
        }
    }

    func testUnratedMidSetTooHardAndUnfinishedItemsIgnoreEvidence() {
        let cases = [
            item(id: 2, effort: nil, tracking: poor),
            item(id: 2, effort: .okay, tracking: poor, midSetTooHard: true),
            item(id: 2, effort: .okay, tracking: poor, completion: .stoppedEarly)
        ]
        for evidence in cases {
            let facts = AdaptiveFacts(evidence: [evidence], calibrations: [Fixtures.calibration()])
            XCTAssertEqual(Fixtures.profile(facts, parameters: enabled), Fixtures.profile(facts),
                           "\(String(describing: evidence.effort)) \(evidence.completion)")
        }
    }

    // MARK: - Coding

    func testEvidenceRoundTripsThroughAnExport() throws {
        let facts = AdaptiveFacts(evidence: [item(id: 2, effort: .okay, tracking: good)],
                                  calibrations: [Fixtures.calibration()])
        let snapshot = AdaptiveReplay.snapshot(facts: facts, builtExerciseIDs: Fixtures.allBuiltExerciseIDs,
                                               parameters: enabled, calendar: Fixtures.calendar,
                                               asOf: Fixtures.date(day: 20), appVersion: "test")

        let encoded = try AdaptiveExport.encode(snapshot)
        let decoded = try AdaptiveExport.decode(encoded)

        XCTAssertEqual(decoded.facts.evidence.first?.trackingEvidence, good)
        XCTAssertEqual(decoded.parameters.usesTrackingEvidence, true)
        XCTAssertEqual(try AdaptiveExport.encode(decoded), encoded)
    }

    func testFactsAndParametersWithoutTheFieldsEncodeAsBeforeAndStillDecode() throws {
        let evidence = item(id: 2, effort: .okay, tracking: nil)
        let evidenceData = try JSONEncoder().encode(evidence)
        let parameterData = try JSONEncoder().encode(PolicyParameters.standard)

        XCTAssertFalse(String(decoding: evidenceData, as: UTF8.self).contains("trackingEvidence"))
        XCTAssertFalse(String(decoding: parameterData, as: UTF8.self).contains("usesTrackingEvidence"))
        XCTAssertEqual(try JSONDecoder().decode(AdaptiveEvidence.self, from: evidenceData), evidence)
        let old = """
        {"easyStreakToIncrease":2,"tooHardReduction":0.25,"recencyWindowDays":28,"absenceDays":14,
         "harderSampleCooldownDays":7}
        """
        XCTAssertEqual(try JSONDecoder().decode(PolicyParameters.self, from: Data(old.utf8)), .standard)
    }

    func testDecodingNormalizesStoredEvidence() throws {
        let json = """
        {"status":"failed","trackedReps":-1,"rangeOfMotion":0.2,"tempoConsistency":0.3,"setupConfidence":0.9}
        """

        let decoded = try JSONDecoder().decode(TrackingEvidence.self, from: Data(json.utf8))

        XCTAssertEqual(decoded, TrackingEvidence(status: .failed, trackedReps: 0))
    }

    func testReplayComparisonNamesTheFlagAsADifference() {
        let snapshot = AdaptiveReplay.snapshot(facts: Fixtures.seededFacts(),
                                               builtExerciseIDs: Fixtures.allBuiltExerciseIDs,
                                               calendar: Fixtures.calendar, asOf: Fixtures.date(day: 2),
                                               appVersion: "test")

        let report = ReplayComparison.compare(snapshot, parameters: enabled).report

        XCTAssertTrue(report.contains("usesTrackingEvidence: false → true"), report)
    }

    // MARK: - Helpers

    private func assess(rom: Double?, tempo: Double? = nil, setup: Double? = nil) -> TrackingAssessment {
        TrackingAssessment(TrackingEvidence(status: .reliable, trackedReps: 3, rangeOfMotion: rom,
                                            tempoConsistency: tempo, setupConfidence: setup))
    }

    /// Three days of the same rating after a calibration, each carrying `tracking`.
    private func history(effort: EffortFeedback, tracking: TrackingEvidence?) -> AdaptiveFacts {
        AdaptiveFacts(evidence: (1...3).map { item(id: $0 + 1, day: $0, effort: effort, tracking: tracking) },
                      calibrations: [Fixtures.calibration()])
    }

    private func item(id: Int, day: Int = 1, effort: EffortFeedback?, tracking: TrackingEvidence?,
                      tracker: TrackerObservation = TrackerObservation(status: .tracked, observed: .reps(3)),
                      midSetTooHard: Bool = false, completion: CompletionReason = .completed) -> AdaptiveEvidence {
        AdaptiveEvidence(id: Fixtures.id(id), recordedAt: Fixtures.date(day: day), source: .adaptive, family: .push,
                         variant: Fixtures.wall, prescribed: .reps(3), confirmed: .reps(3), confirmation: .user,
                         tracker: tracker, effort: effort, midSetTooHard: midSetTooHard, completion: completion,
                         trackingEvidence: tracking)
    }
}
