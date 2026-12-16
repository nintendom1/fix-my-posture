import XCTest
@testable import PostureAnalysisApp

/// Replaying a recording through the pipeline reproduces what the phone counted, so a recording can test a fix.
@MainActor
final class WorkoutSessionReplayTests: XCTestCase {
    /// Every catalog exercise's demonstration, recorded through the coach, replays to the same reps.
    func testRecordedWorkoutsReplayToTheSameReps() throws {
        for exercise in ExerciseCatalog.all {
            let store = MemoryWorkoutRecordingStore()
            let recorder = WorkoutSessionRecorder(store: store)
            let harness = WorkoutCoachHarness.make(preferences: InMemoryPreferences(), initialExercise: exercise.id,
                                                   recorder: recorder)
            harness.model.onAppear(isApplicationActive: true)
            harness.camera.emit(.running)
            var time = 0.0
            for _ in 0..<10 { emit(exercise, at: &time, harness) }
            harness.model.send(.start)
            while time < exercise.guide.motion.duration * 2 + 1 { emit(exercise, at: &time, harness) }

            let text = "[\n" + store.writer(for: recorder.id).lines.joined(separator: ",\n") + "\n]\n"
            let frames = try WorkoutSessionReplayer.replay(WorkoutSessionFile(text: text))
            XCTAssertFalse(frames.flatMap(\.recorded.reps).isEmpty, "\(exercise.id.rawValue): the recording counted reps.")
            XCTAssertTrue(frames.contains { $0.recorded.counting == true }, "\(exercise.id.rawValue): the set was counting.")
            for frame in frames where frame.recorded != frame.replayed {
                XCTFail("\(exercise.id.rawValue) line \(frame.line): recorded \(frame.recorded), replayed \(frame.replayed)")
            }
        }
    }

    func testStrictReplayReproducesAViewSwitchDuringTheSet() throws {
        let exercise = try XCTUnwrap(ExerciseCatalog.all.first { $0.id == .hammerCurl })
        XCTAssertTrue(exercise.hasViewChoice)
        let store = MemoryWorkoutRecordingStore()
        let recorder = WorkoutSessionRecorder(store: store)
        let harness = WorkoutCoachHarness.make(preferences: InMemoryPreferences(), initialExercise: exercise.id,
                                               recorder: recorder)
        harness.model.onAppear(isApplicationActive: true)
        harness.camera.emit(.running)
        var time = 0.0
        for _ in 0..<10 { emit(exercise, at: &time, harness) }
        harness.model.send(.start)
        for _ in 0..<5 { emit(exercise, at: &time, harness) }
        XCTAssertEqual(harness.model.session.phase, .exercising)
        let repsBeforeSwitch = harness.model.session.repCount
        harness.model.send(.setCameraView(.locked(.sideOn)))
        XCTAssertEqual(harness.model.session.phase, .exercising)
        XCTAssertEqual(harness.model.session.repCount, repsBeforeSwitch)

        let sideView = exercise.inView(.side)
        while time < exercise.guide.motion.duration * 2 + 1 { emit(sideView, at: &time, harness) }
        let lines = store.writer(for: recorder.id).lines
        let text = "[\n" + lines.joined(separator: ",\n") + "\n]\n"
        let file = try WorkoutSessionFile(text: text)
        XCTAssertTrue(file.records.contains { $0.record["k"] as? String == "pipe"
            && $0.record["control"] as? String == "exercise"
            && $0.record["cameraView"] as? String == "side" }, "The recording contains the mid-set side view.")

        let frames = try WorkoutSessionReplayer.replay(file)
        for frame in frames where frame.recorded != frame.replayed {
            XCTFail("line \(frame.line): recorded \(frame.recorded), replayed \(frame.replayed)")
        }
        XCTAssertGreaterThan(frames.reduce(0) { $0 + $1.recorded.reps.count }, 0,
                             "The harness recording counted reps across the view switch.")
    }

    func testMissingAlternateHeaderEntryFallsBackToThisBuildsView() throws {
        let exercise = try XCTUnwrap(ExerciseCatalog.all.first { $0.id == .hammerCurl })
        XCTAssertTrue(exercise.hasViewChoice)
        let header: [String: Any] = ["exercises": [exercise.id.rawValue: ["cameraView": exercise.usualView.rawValue]]]
        let definitions = try WorkoutSessionReplayer.definitions(header, catalog: [exercise])
        let control = try WorkoutSessionReplayer.control(
            ["control": "exercise", "exercise": exercise.id.rawValue, "cameraView": "side", "epoch": 2],
            line: 3, exercises: definitions)
        guard case .exercise(let selected?, _) = control else {
            return XCTFail("The recorded alternate view resolves to a definition.")
        }
        XCTAssertEqual(selected.cameraView, .side)
    }

    func testStrictReplayChecksDriftAgainstTheSelectedViewEntry() throws {
        let exercise = try XCTUnwrap(ExerciseCatalog.all.first { $0.id == .hammerCurl })
        let side = exercise.inView(.side)
        // The side view needs either arm (no fixed required joints), so a recorded extra joint is drift.
        let required = (side.requiredJoints.map(\.rawValue) + [LandmarkType.leftHip.rawValue]).sorted()
        let header: [String: Any] = ["exercises": [
            exercise.id.rawValue: ["cameraView": exercise.usualView.rawValue],
            "\(exercise.id.rawValue).side": ["cameraView": "side", "required": required],
        ]]

        do {
            _ = try WorkoutSessionReplayer.definitions(header, catalog: [exercise])
            XCTFail("The recorded side-view joints must match that view's definition.")
        } catch let error as ReplayError {
            guard case .definitionDrift(let field, let id) = error else {
                return XCTFail("Expected side-view definition drift, got \(error).")
            }
            XCTAssertEqual(field, "required")
            XCTAssertEqual(id, exercise.id.rawValue)
        }
    }

    func testUnsupportedCameraViewIsReportedForAnExerciseWithoutThatView() throws {
        let exercise = LateralRaiseExercise.definition()
        let definitions = try WorkoutSessionReplayer.definitions(["exercises": [:]], catalog: [exercise])
        do {
            _ = try WorkoutSessionReplayer.control(
                ["control": "exercise", "exercise": exercise.id.rawValue, "cameraView": "side", "epoch": 1],
                line: 4, exercises: definitions)
            XCTFail("A single-view exercise cannot replay the side view.")
        } catch let error as ReplayError {
            guard case .unsupportedCameraView(let view, let id, let line) = error else {
                return XCTFail("Expected unsupported view, got \(error).")
            }
            XCTAssertEqual(view, "side")
            XCTAssertEqual(id, exercise.id.rawValue)
            XCTAssertEqual(line, 4)
        }
    }

    func testCurrentBuildReplayIgnoresRecordedAlternateViewConfiguration() throws {
        let exercise = try XCTUnwrap(ExerciseCatalog.all.first { $0.id == .hammerCurl })
        XCTAssertTrue(exercise.hasViewChoice)
        let current = exercise.inView(.side)
        var headerEntry: [String: Any] = ["cameraView": "side"]
        if current.diagnostics != nil { headerEntry["configuration"] = ["confirmationSamples": -100] }
        let header: [String: Any] = ["exercises": [exercise.id.rawValue: ["cameraView": exercise.usualView.rawValue],
                                                        "\(exercise.id.rawValue).side": headerEntry]]

        let definitions = try WorkoutSessionReplayer.definitions(header, catalog: [exercise], currentBuild: true)
        XCTAssertEqual(definitions["\(exercise.id.rawValue).side"]?.diagnostics?.configurationJSON,
                       current.diagnostics?.configurationJSON)
    }

    /// A hammer-curl recording from before camera views: the user turns side-on mid-set, so the far arm is gone from
    /// 1.10 on. That build lost framing, and stopped counting, once the arm had been missing 0.3 s; strict replay must
    /// too, without stance detection or the turn's alternative views.
    func testStrictReplayRunsTheLegacyPipelineForARecordingWithoutStance() throws {
        let file = try WorkoutSessionFile(text: Self.sideOnTurnRecording(withStance: false))
        XCTAssertFalse(WorkoutSessionReplayer.recordsStance(file, catalog: ExerciseCatalog.all))

        let frames = try WorkoutSessionReplayer.replay(file)

        XCTAssertTrue(frames.contains { $0.t > 1.3 && $0.recorded.reliable == false && $0.recorded.counting == false },
                      "The recording lost framing after the turn.")
        assertFramingAndCountingReplayed(frames)
    }

    /// The same set recorded by a build that detects stance, which bridges the turn with the side-on view's framing.
    func testStrictReplayRunsTheTurningRulesForARecordingWithStance() throws {
        let file = try WorkoutSessionFile(text: Self.sideOnTurnRecording(withStance: true))
        XCTAssertTrue(WorkoutSessionReplayer.recordsStance(file, catalog: ExerciseCatalog.all))

        let frames = try WorkoutSessionReplayer.replay(file)

        XCTAssertTrue(frames.filter { $0.t > 1 }.allSatisfy { $0.recorded.reliable == true && $0.recorded.counting == true },
                      "The recording kept counting through the turn.")
        assertFramingAndCountingReplayed(frames)
    }

    func testAStanceReadingEventOrOtherViewEntryMarksARecordingThatDetectedStance() throws {
        let header = #"{"k":"header","id":"x","jointOrder":["nose"],"exercises":{"hammer_curl":{"cameraView":"front"}}}"#
        let withSideView = #"{"k":"header","id":"x","jointOrder":["nose"],"exercises":{"hammer_curl":{"cameraView":"front"},"hammer_curl.side":{"cameraView":"side"}}}"#
        let frame = #"{"k":"f","t":0.1,"ts":5,"p":true,"wh":[1080,1920],"j":[[540,300,0.9]]}"#
        let readFrame = #"{"k":"f","t":0.1,"ts":5,"p":true,"st":"facing","wh":[1080,1920],"j":[[540,300,0.9]]}"#
        let stanceEvent = #"{"k":"e","t":0.2,"type":"stance","settled":"side","turning":false}"#
        func recordsStance(_ records: String...) throws -> Bool {
            let file = try WorkoutSessionFile(text: "[\n" + records.joined(separator: ",\n") + "\n]")
            return WorkoutSessionReplayer.recordsStance(file, catalog: ExerciseCatalog.all)
        }

        XCTAssertFalse(try recordsStance(header, frame))
        XCTAssertTrue(try recordsStance(header, readFrame))
        XCTAssertTrue(try recordsStance(header, frame, stanceEvent))
        XCTAssertTrue(try recordsStance(withSideView, frame))
    }

    /// Replay reproduced every frame's framing reliability and counting flag.
    private func assertFramingAndCountingReplayed(_ frames: [WorkoutSessionReplayer.Frame],
                                                  file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(frames.count, 17, file: file, line: line)
        for frame in frames where frame.recorded.reliable != frame.replayed.reliable
            || frame.recorded.counting != frame.replayed.counting {
            XCTFail("t \(frame.t): recorded \(frame.recorded), replayed \(frame.replayed)", file: file, line: line)
        }
    }

    /// A synthetic hammer-curl set: the front start pose to 1.0, then side-on, where the far arm is hidden, at 1.10,
    /// 1.21, 1.31… Each frame carries the framing and counting its build decided: a build without stance detection
    /// loses the side-on body 0.3 s after the last front frame, and one with it bridges the turn.
    private static func sideOnTurnRecording(withStance: Bool) throws -> String {
        let front = HammerCurlExercise.definition()
        let side = front.inView(.side)
        let joints = LandmarkType.allCases
        func line(_ object: [String: Any]) throws -> String {
            String(decoding: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self)
        }
        var lines = [
            try line(["k": "header", "id": "synthetic", "jointOrder": joints.map(\.rawValue),
                      "exercises": [front.id.rawValue: ["cameraView": front.cameraView.rawValue]]]),
            try line(["k": "pipe", "t": 0, "control": "exercise", "exercise": front.id.rawValue, "epoch": 1]),
            try line(["k": "pipe", "t": 0, "control": "sessionPhase", "phase": "exercising"]),
            try line(["k": "pipe", "t": 0, "control": "counting", "counting": true])
        ]
        for time in (0...10).map({ Double($0) / 10 }) + [1.10, 1.21, 1.31, 1.41, 1.51, 1.61] {
            let turned = time > 1.05
            let frame = ReadyPoseFixtures.demoFrame(turned ? side : front, motionTime: 0, at: time)
            let lostSideOn = !withStance && time > 1.3
            var record: [String: Any] = [
                "k": "f", "t": time, "ts": time, "p": true,
                "cnt": !lostSideOn, "fr": ["ok": time >= 0.6 && !lostSideOn],
                "wh": [Double(frame.pose.imageWidth), Double(frame.pose.imageHeight)],
                "j": joints.map { joint -> Any in
                    guard let landmark = frame.pose[joint] else { return NSNull() }
                    return [Double(landmark.imageLocation.x), Double(landmark.imageLocation.y), landmark.confidence]
                }
            ]
            if withStance { record["st"] = turned ? "side" : "facing" }
            lines.append(try line(record))
        }
        return "[\n" + lines.joined(separator: ",\n") + "\n]\n"
    }

    func testOnlyACutOffFinalRecordIsTolerated() throws {
        let start = """
        [
        {"k":"header","id":"x","jointOrder":["nose"],"exercises":{}},
        {"k":"pipe","t":0,"control":"exercise","exercise":"shoulder_press","epoch":1},
        {"k":"f","t":0.1,"ts":5,"p":true,"wh":[1080,1920],"j":[[540,300,0.9]]},
        """
        XCTAssertEqual(try WorkoutSessionReplayer.replay(WorkoutSessionFile(text: start + "\n{\"k\":\"f\",\"t\":0.2,\"p\":tr")).count, 1,
                       "A crash mid-write leaves a cut-off last record, which is skipped.")
        XCTAssertEqual(try WorkoutSessionReplayer.replay(WorkoutSessionFile(text: start)).count, 1, "An unclosed array reads.")
        XCTAssertThrowsError(try WorkoutSessionFile(text: start + "\n{\"k\":\"f\",broken},\n{\"k\":\"end\",\"t\":1}\n]"),
                             "A bad record before the end is corruption, not truncation.")
        XCTAssertThrowsError(try WorkoutSessionFile(text: start + "\n\"k\":\"f\"},\n{\"k\":\"end\",\"t\":1}\n]"),
                             "A record that lost its opening brace is corruption too.")
        XCTAssertThrowsError(try WorkoutSessionFile(text: start + "\n{\"k\":\"f\",broken}\n]"),
                             "A closed recording wasn't cut off, so a bad last record is corruption.")
    }

    func testRecordsTheReplayCannotReproduceAreErrors() {
        let header = #"{"k":"header","id":"x","jointOrder":["nose"],"exercises":{}}"#
        let press = #"{"k":"pipe","t":0,"control":"exercise","exercise":"lateral_raise","cameraView":"front","epoch":1}"#
        let frame = #"{"k":"f","t":0.1,"ts":5,"p":true,"wh":[1080,1920],"j":[[540,300,0.9]]}"#
        func replay(_ records: String...) throws {
            _ = try WorkoutSessionReplayer.replay(WorkoutSessionFile(text: "[\n" + records.joined(separator: ",\n") + "\n]"))
        }
        XCTAssertNoThrow(try replay(header, press, frame))
        XCTAssertThrowsError(try replay(header, frame), "A frame before any exercise")
        XCTAssertThrowsError(try replay(header, #"{"k":"pipe","t":0,"control":"exercise","exercise":"gone","epoch":1}"#),
                             "An exercise this build doesn't have")
        XCTAssertThrowsError(try replay(header, press.replacingOccurrences(of: "front", with: "side")), "A view the exercise doesn't use")
        XCTAssertThrowsError(try replay(header, #"{"k":"pipe","t":0,"control":"teleport"}"#), "An unknown control")
        XCTAssertThrowsError(try replay(header, #"{"k":"pipe","t":0,"control":"sessionPhase","phase":"dancing"}"#), "An unknown phase")
        XCTAssertThrowsError(try replay(header, press, frame.replacingOccurrences(of: #""wh":[1080,1920],"#, with: "")),
                             "A frame with no image size yet")
        XCTAssertThrowsError(try replay(#"{"k":"header","id":"x","exercises":{}}"#, press), "No joint order")
        XCTAssertThrowsError(try replay(header, press, frame.replacingOccurrences(of: #""p":true,"#, with: "")), "No processed flag")
        XCTAssertThrowsError(try replay(header, press, frame.replacingOccurrences(of: #""p":true"#, with: #""p":"true""#)),
                             "A processed flag that isn't a boolean")
        XCTAssertThrowsError(try replay(header, press, frame, frame.replacingOccurrences(of: "[1080,1920]", with: "[0,1920]")),
                             "An invalid image size after a valid one")
        let drifted = #"{"k":"header","id":"x","jointOrder":["nose"],"exercises":{"shoulder_press":{"required":["nose"]}}}"#
        XCTAssertThrowsError(try replay(drifted, press, frame), "Required joints that changed since the recording")
    }

    func testCurrentBuildReplayIgnoresRecordedConfigurationAndRequiredJoints() throws {
        let header = #"{"k":"header","id":"x","jointOrder":["nose"],"exercises":{"sit_to_stand":{"required":["nose"],"anyOfRequired":[["nose"]],"configuration":{"seatedMaxRatio":0.35,"standMinRatio":0.4,"bootstrapSeatedMaxRatio":0.4,"bootstrapStandMinRatio":0.9}}}}"#
        let exercise = #"{"k":"pipe","t":0,"control":"exercise","exercise":"sit_to_stand","cameraView":"front","epoch":1}"#
        let frame = #"{"k":"f","t":0.1,"ts":5,"p":true,"wh":[1080,1920],"j":[[540,300,0.9]]}"#
        let file = try WorkoutSessionFile(text: "[\n\(header),\n\(exercise),\n\(frame)\n]")
        XCTAssertThrowsError(try WorkoutSessionReplayer.replay(file), "Strict mode still rejects required-joint drift.")

        let frames = try WorkoutSessionReplayer.replay(file, currentBuild: true)
        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(frames.first?.exerciseID, "sit_to_stand")

        let catalogExercise = try XCTUnwrap(ExerciseCatalog.all.first { $0.id == .sitToStand })
        let definitions = try WorkoutSessionReplayer.definitions(file.header, catalog: ExerciseCatalog.all,
                                                                 currentBuild: true)
        let replayExercise = try XCTUnwrap(definitions["sit_to_stand"])
        XCTAssertEqual(replayExercise.requiredJoints, catalogExercise.requiredJoints)
        XCTAssertEqual(replayExercise.anyOfRequiredJoints, catalogExercise.anyOfRequiredJoints)
        XCTAssertEqual(replayExercise.diagnostics?.configurationJSON, catalogExercise.diagnostics?.configurationJSON,
                       "Current-build replay keeps the catalog's current thresholds.")

        let partial = try XCTUnwrap(catalogExercise.reducedRange?())
        let replayPartial = try XCTUnwrap(definitions["sit_to_stand.\(WorkoutSessionLines.reducedRangeVariant)"])
        XCTAssertEqual(replayPartial.diagnostics?.configurationJSON, partial.diagnostics?.configurationJSON)
    }

    /// The push-up phone-distance limits round-trip through the recording header, strict replay runs the recorded
    /// limits, and a recording from before the wrist limit replays without it.
    func testStrictReplayRunsTheRecordedPhoneDistanceLimits() throws {
        var header = try Self.pushUpHeader()
        func pushUp(currentBuild: Bool = false) throws -> ExerciseDefinition {
            try XCTUnwrap(WorkoutSessionReplayer.definitions(header, catalog: ExerciseCatalog.all,
                                                             currentBuild: currentBuild)["push_up"])
        }
        func recordPushUp(_ change: (inout [String: Any]) -> Void) throws {
            try Self.changePushUpEntry(in: &header, change)
        }

        XCTAssertEqual(try pushUp().maximumShoulderSpan, 0.23)
        XCTAssertNil(try pushUp().maximumWristHeightFraction, "Push-ups set no wrist limit.")

        try recordPushUp { entry in
            entry["maximumShoulderSpan"] = 0.32
            entry["maximumWristHeightFraction"] = 0.7
        }
        XCTAssertEqual(try pushUp().maximumShoulderSpan, 0.32, "Strict replay runs the recorded limits.")
        XCTAssertEqual(try pushUp().maximumWristHeightFraction, 0.7)
        XCTAssertNil(try pushUp(currentBuild: true).maximumWristHeightFraction,
                     "Current-build replay keeps this build's limits.")

        try recordPushUp { entry in entry["maximumWristHeightFraction"] = nil }
        XCTAssertNil(try pushUp().maximumWristHeightFraction, "An older recording ran without the wrist limit.")
        XCTAssertEqual(try pushUp().maximumShoulderSpan, 0.32)
    }

    /// Strict replay runs the supported-shoulder rule a push-up recording carries, and a recording from before the
    /// rule replays without it in counting and framing. Current-build replay always runs it.
    func testStrictReplayRunsSupportedShouldersOnlyWhenRecorded() throws {
        var header = try Self.pushUpHeader()
        func rule(currentBuild: Bool = false) throws -> SupportedShoulderRule? {
            try XCTUnwrap(WorkoutSessionReplayer.definitions(header, catalog: ExerciseCatalog.all,
                                                             currentBuild: currentBuild)["push_up"]).supportedShoulders
        }
        let standard = try XCTUnwrap(PushUpConfiguration.standard.supportedShoulders)
        XCTAssertEqual(try rule(), standard, "The header records the rule.")

        try Self.changePushUpEntry(in: &header) { entry in
            var configuration = try XCTUnwrap(entry["configuration"] as? [String: Any])
            configuration["supportedShoulderConfidence"] = 0.35
            entry["configuration"] = configuration
        }
        XCTAssertEqual(try rule()?.minimumConfidence, 0.35, "Strict replay runs the recorded floor.")

        try Self.changePushUpEntry(in: &header) { entry in
            var configuration = try XCTUnwrap(entry["configuration"] as? [String: Any])
            for name in ["supportedShoulderConfidence", "supportingArmConfidence", "maximumSupportedShoulderDrift"] {
                configuration[name] = nil
            }
            entry["configuration"] = configuration
        }
        XCTAssertNil(try rule(), "An older recording ran without supported shoulders.")
        XCTAssertEqual(try rule(currentBuild: true), standard, "Current-build replay keeps this build's rule.")

        // The analyzer is built from the same rebuilt configuration.
        let json = try XCTUnwrap(
            WorkoutSessionReplayer.definitions(header, catalog: ExerciseCatalog.all)["push_up"]?.diagnostics?.configurationJSON)
        let rebuilt = try JSONDecoder().decode(PushUpConfiguration.self, from: Data(json.utf8))
        XCTAssertEqual(rebuilt.supportedShoulderConfidence, rebuilt.minimumJointConfidence)
        XCTAssertNil(rebuilt.supportedShoulders)
    }

    /// A recording header from this build with the push-up in its catalog.
    private static func pushUpHeader() throws -> [String: Any] {
        let context = WorkoutRecordingContext(startedAt: Date(timeIntervalSince1970: 1_800_000_000),
                                              timeZone: TimeZone(secondsFromGMT: 0) ?? .current,
                                              exercises: [PushUpExercise.definition()], plan: nil,
                                              settings: WorkoutSettings(), tiltWarningsEnabled: false,
                                              isCoachMuted: true, isMicMuted: true)
        let app = WorkoutSessionLines.AppInfo(version: "1", build: "1", configuration: "Test", deviceModel: "synthetic",
                                              systemVersion: "1")
        let line = WorkoutSessionLines.header(id: UUID(), context: context, app: app).serialized
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
    }

    private static func changePushUpEntry(in header: inout [String: Any],
                                          _ change: (inout [String: Any]) throws -> Void) throws {
        var exercises = try XCTUnwrap(header["exercises"] as? [String: Any])
        var entry = try XCTUnwrap(exercises["push_up"] as? [String: Any])
        try change(&entry)
        exercises["push_up"] = entry
        header["exercises"] = exercises
    }

    func testPhaseLabelsParseBack() {
        let phases: [WorkoutPhase] = [.choosingExercise, .framing, .ready, .exercising, .paused(.user), .paused(.background),
                                      .paused(.interruption), .paused(.inactive), .resting, .changingExercise(previous: .exercising),
                                      .exerciseComplete, .ended]
        for phase in phases {
            XCTAssertEqual(WorkoutSessionReplayer.phase(WorkoutStateSnapshot.label(phase)), phase)
        }
    }

    /// Recordings pulled with `make diagnostics`, when `FMP_SESSION_DIR` (or `TEST_RUNNER_FMP_SESSION_DIR`) names their
    /// folder: each must replay to the reps the phone counted. The report lists every attempt the analyzers let go.
    /// Run with `make replay-sessions`; real recordings never enter the repository.
    func testLocalRecordingsReplayToWhatThePhoneCounted() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["FMP_SESSION_DIR"] ?? environment["TEST_RUNNER_FMP_SESSION_DIR"] else {
            throw XCTSkip("Set FMP_SESSION_DIR, or run make replay-sessions.")
        }
        let folder = URL(fileURLWithPath: path)
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" && !$0.lastPathComponent.contains(".summary.") && !$0.lastPathComponent.contains(".notes.") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        let currentBuild = ["FMP_REPLAY_CURRENT", "TEST_RUNNER_FMP_REPLAY_CURRENT"]
            .compactMap { environment[$0] }
            .contains { ["1", "true", "yes"].contains($0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) }
        var report = currentBuild ? "Current-build replay; recorded exercise configurations and framing requirements are ignored.\n" : ""
        defer {
            // Written whatever happens, so a failed run never leaves an older report looking current.
            let attachment = XCTAttachment(string: report)
            attachment.name = "replay-report.txt"
            attachment.lifetime = .keepAlways
            add(attachment)
            if let out = environment["FMP_REPLAY_REPORT"] ?? environment["TEST_RUNNER_FMP_REPLAY_REPORT"] {
                do {
                    try report.write(toFile: out, atomically: true, encoding: .utf8)
                } catch {
                    XCTFail("Couldn't write the replay report to \(out): \(error)")
                }
            }
        }
        if files.isEmpty {
            report = "No recordings in \(path).\n"
            XCTFail("No recordings in \(path); pull some with make diagnostics.")
        }
        for url in files {
            let name = url.lastPathComponent
            let frames: [WorkoutSessionReplayer.Frame]
            do {
                let file = try WorkoutSessionFile(url: url)
                frames = try WorkoutSessionReplayer.replay(file, currentBuild: currentBuild)
            } catch {
                report += "\(name): CAN'T REPLAY: \(error)\n"
                XCTFail("\(name): \(error)")
                continue
            }
            let differing = frames.filter { $0.recorded != $0.replayed }
            if currentBuild {
                report += "\(name): \(frames.count) analyzed frames\n"
                let exerciseIDs = Set(frames.map(\.exerciseID)).sorted()
                for id in exerciseIDs {
                    let exerciseFrames = frames.filter { $0.exerciseID == id }
                    report += "  \(id): phone count \(exerciseFrames.flatMap(\.recorded.reps).count), "
                        + "replayed count \(exerciseFrames.flatMap(\.replayed.reps).count)\n"
                }
            } else {
                report += "\(name): \(frames.count) analyzed frames, \(frames.flatMap(\.recorded.reps).count) reps on the phone, "
                    + "\(frames.flatMap(\.replayed.reps).count) replayed, \(differing.isEmpty ? "identical" : "\(differing.count) frames DIFFER")\n"
            }
            for frame in differing.prefix(5) {
                report += String(format: "  DIFFERS t %.1f (line %d)\n", frame.t, frame.line)
                    + "    phone:  \(frame.recorded)\n    replay: \(frame.replayed)\n"
            }
            if !currentBuild, !differing.isEmpty { XCTFail("\(name): \(differing.count) frames differ; see the report.") }
            for frame in frames {
                for rejection in frame.rejections {
                    report += String(format: "  t %.1f  ", frame.t)
                        + "\(rejection.side.map { "\($0.rawValue): " } ?? "")\(Self.describe(rejection.reason))\n"
                }
            }
        }
    }

    /// The viewer's wording for why an attempt was let go.
    private static func describe(_ reason: RepRejectionReason) -> String {
        func stage(_ stage: RepAttemptStage) -> String {
            switch stage {
            case .atStart: return "at the start"
            case .moving: return "partway"
            case .reachedEnd: return "after reaching the counted end"
            }
        }
        switch reason {
        case .tooFast(let duration, let minimum):
            return String(format: "too fast: %.2f s, the minimum is %.2f s", duration, minimum)
        case .partialEnd(let reached):
            return "only \(reached.map(\.rawValue).sorted().joined(separator: "+")) reached the counted end"
        case .trackingGap(let seconds, let maximum, let at):
            return String(format: "tracking gap of %.2f s (over %.2f s) ", seconds, maximum) + stage(at)
        case .countingStopped(let at): return "counting stopped \(stage(at))"
        case .sideSwitched(let at): return "switched to the other side \(stage(at))"
        case .referenceExpired(let at): return "away from the start too long \(stage(at))"
        }
    }

    private func emit(_ exercise: ExerciseDefinition, at time: inout TimeInterval, _ harness: WorkoutCoachHarness) {
        harness.scheduler.advance(by: 0.1)
        time += 0.1
        harness.camera.emit(.frame(ReadyPoseFixtures.demoFrame(exercise, motionTime: time, at: time)))
    }
}
