#if DEBUG
import SwiftData
import UIKit
import XCTest
@testable import PostureAnalysisApp

final class AgentBridgeConfigTests: XCTestCase {
    func testMissingOrEmptyJSONMeansNoBridge() throws {
        XCTAssertNil(try AgentLaunchConfig.parse(nil))
        XCTAssertNil(try AgentLaunchConfig.parse("   "))
    }

    func testEmptyObjectUsesDefaults() throws {
        let config = try XCTUnwrap(AgentLaunchConfig.parse("{}"))
        XCTAssertFalse(config.sandbox)
        XCTAssertNil(config.seed)
        XCTAssertNil(config.now)
        XCTAssertNil(config.route)
        XCTAssertFalse(config.skipOpening)
        XCTAssertFalse(config.reduceMotion)
        XCTAssertNil(config.textSize)
        XCTAssertEqual(config.audioGain, 0.15)
    }

    func testEveryKeyIsRead() throws {
        let json = """
        {"sandbox":true,"seed":7,"now":"2026-12-15T08:30:00Z","route":"progress","skipOpening":true,
         "reduceMotion":true,"textSize":"accessibility3","audioGain":0.4}
        """
        let config = try XCTUnwrap(AgentLaunchConfig.parse(json))
        XCTAssertTrue(config.sandbox)
        XCTAssertEqual(config.seed, 7)
        XCTAssertEqual(config.now, ISO8601DateFormatter().date(from: "2026-12-15T08:30:00Z"))
        XCTAssertEqual(config.route, "progress")
        XCTAssertTrue(config.skipOpening)
        XCTAssertTrue(config.reduceMotion)
        XCTAssertEqual(config.textSize, "accessibility3")
        XCTAssertEqual(config.audioGain, 0.4)
    }

    func testAudioGainIsClampedToZeroThroughOne() throws {
        XCTAssertEqual(try XCTUnwrap(AgentLaunchConfig.parse("{\"audioGain\":5}")).audioGain, 1)
        XCTAssertEqual(try XCTUnwrap(AgentLaunchConfig.parse("{\"audioGain\":-2}")).audioGain, 0)
    }

    func testMalformedJSONThrows() {
        XCTAssertThrowsError(try AgentLaunchConfig.parse("{not json"))
        XCTAssertThrowsError(try AgentLaunchConfig.parse("{\"sandbox\":\"yes\"}"))
    }

    func testCommandAndResponseRoundTrip() throws {
        let command = try AgentCommand.decoder.decode(
            AgentCommand.self,
            from: Data("{\"command\":\"setNow\",\"date\":\"2026-12-15T08:30:00Z\"}".utf8)
        )
        XCTAssertEqual(command.command, "setNow")
        XCTAssertNotNil(command.date)
        let response = AgentResponse.success(n: "3", command: "state", data: ["a": 1, "b": ["x", true]])
        let decoded = try JSONDecoder().decode(AgentResponse.self, from: AgentResponse.encoder.encode(response))
        XCTAssertEqual(decoded, response)
    }

    func testReducedMotionIsRequestedOrSystemNeverLowered() {
        XCTAssertTrue(AgentMotion.reduceMotion(requested: true, system: false))
        XCTAssertTrue(AgentMotion.reduceMotion(requested: false, system: true))
        XCTAssertTrue(AgentMotion.reduceMotion(requested: true, system: true))
        XCTAssertFalse(AgentMotion.reduceMotion(requested: false, system: false))
    }

    func testViewsReadTheEffectiveReduceMotionValueSoTheRequestReachesThem() throws {
        let appDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: appDirectory, includingPropertiesForKeys: nil))
        var readers = 0
        for case let file as URL in enumerator where file.pathExtension == "swift" && !file.path.contains("/Tests/") && !file.path.contains("/AgentBridge/") {
            let text = try String(contentsOf: file, encoding: .utf8)
            if text.contains("@Environment(\\.effectiveReduceMotion)") { readers += 1 }
            XCTAssertFalse(text.contains("@Environment(\\.accessibilityReduceMotion)"),
                           "\(file.lastPathComponent) must read \\.effectiveReduceMotion")
        }
        XCTAssertGreaterThanOrEqual(readers, 9)
    }

    func testTextSizeNamesMapToDynamicTypeSizes() {
        XCTAssertEqual(AgentTextSize.dynamicTypeSize(named: "accessibility5"), .accessibility5)
        XCTAssertEqual(AgentTextSize.dynamicTypeSize(named: "large"), .large)
        XCTAssertNil(AgentTextSize.dynamicTypeSize(named: "huge"))
    }
}

final class AgentBridgeLayoutTests: XCTestCase {
    private func element(_ label: String, _ frame: CGRect, interactive: Bool = false) -> AgentLayoutElement {
        AgentLayoutElement(label: label, identifier: "", kind: interactive ? "button" : "text",
                           isInteractive: interactive, frame: frame)
    }

    func testOverlapsAreReportedAndTouchingEdgesAreNot() {
        let report = AgentLayoutReport.analyze([
            element("a", CGRect(x: 0, y: 0, width: 100, height: 50)),
            element("b", CGRect(x: 50, y: 20, width: 100, height: 50)),
            element("c", CGRect(x: 100, y: 0, width: 100, height: 40)),
            element("touching", CGRect(x: -100, y: 0, width: 100, height: 50)),
            element("d", CGRect(x: 0, y: 300, width: 10, height: 10))
        ])
        XCTAssertEqual(report.overlaps, [[0, 1], [1, 2]])
    }

    func testOnlyInteractiveElementsUnder44PointsAreSmallTargets() {
        let report = AgentLayoutReport.analyze([
            element("tiny text", CGRect(x: 0, y: 0, width: 10, height: 10)),
            element("ok button", CGRect(x: 0, y: 100, width: 44, height: 44), interactive: true),
            element("narrow button", CGRect(x: 0, y: 200, width: 30, height: 60), interactive: true),
            element("short button", CGRect(x: 0, y: 300, width: 90, height: 43.9), interactive: true)
        ])
        XCTAssertEqual(report.smallTargets, [2, 3])
    }

    func testReportJSONCarriesCountsAndIndexes() {
        let report = AgentLayoutReport.analyze([element("a", CGRect(x: 0, y: 0, width: 20, height: 20), interactive: true)])
        XCTAssertEqual(report.json["elementCount"], .int(1))
        XCTAssertEqual(report.json["smallTargets"], [0])
    }
}

@MainActor
final class AgentBridgeTransportTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("AgentBridgeTransportTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testCommandsRunInNumericOrderAndAnswerIntoTheOutbox() throws {
        let paths = AgentPaths(root: root)
        var seen: [String] = []
        let transport = AgentFileTransport(paths: paths) { command, n in
            seen.append(n)
            return .success(n: n, command: command.command, data: ["echo": .string(command.command)])
        }
        try transport.start()
        defer { transport.stop() }
        for n in ["10", "2", "1"] {
            try Data("{\"command\":\"c\(n)\"}".utf8).write(to: paths.inbox.appendingPathComponent("\(n).json"))
        }
        XCTAssertEqual(transport.processPending(), 3)
        XCTAssertEqual(seen, ["1", "2", "10"])
        let reply = try JSONDecoder().decode(AgentResponse.self,
                                             from: Data(contentsOf: paths.outbox.appendingPathComponent("10.json")))
        XCTAssertTrue(reply.ok)
        XCTAssertEqual(reply.data?["echo"], "c10")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: paths.inbox.path), [])
        XCTAssertEqual(transport.processPending(), 0)
    }

    func testInvalidCommandFileGetsAnErrorReply() throws {
        let paths = AgentPaths(root: root)
        let transport = AgentFileTransport(paths: paths) { command, n in .success(n: n, command: command.command) }
        try transport.start()
        defer { transport.stop() }
        try Data("nope".utf8).write(to: paths.inbox.appendingPathComponent("5.json"))
        transport.processPending()
        let reply = try JSONDecoder().decode(AgentResponse.self,
                                             from: Data(contentsOf: paths.outbox.appendingPathComponent("5.json")))
        XCTAssertFalse(reply.ok)
        XCTAssertNotNil(reply.error)
    }

    private func readyMarker(_ paths: AgentPaths) throws -> [String: AgentJSON] {
        try JSONDecoder().decode([String: AgentJSON].self,
                                 from: Data(contentsOf: paths.outbox.appendingPathComponent("ready.json")))
    }

    func testOnlyCanonicalNumbersAreCommandNames() {
        XCTAssertEqual(AgentFileTransport.commandNumber(forFileName: "1.json"), 1)
        XCTAssertEqual(AgentFileTransport.commandNumber(forFileName: "123456789.json"), 123456789)
        for name in ["ready.json", "0.json.tmp", "01.json", "007.json", "-1.json", "+1.json", "1.5.json", ".json",
                     "1234567890.json", "1.JSON", "１.json", "1", "1.txt", "a1.json"] {
            XCTAssertNil(AgentFileTransport.commandNumber(forFileName: name), name)
        }
    }

    func testReservedAndMalformedInboxNamesAreDroppedWithoutAReplyOrTouchingReady() throws {
        let paths = AgentPaths(root: root)
        var seen: [String] = []
        let transport = AgentFileTransport(paths: paths) { command, n in
            seen.append(n)
            return .success(n: n, command: command.command)
        }
        try transport.start(readyInfo: ["sandbox": true])
        defer { transport.stop() }
        let before = try readyMarker(paths)
        for name in ["ready.json", "007.json", "x.json", "12345678901.json"] {
            try Data("{\"command\":\"state\"}".utf8).write(to: paths.inbox.appendingPathComponent(name))
        }
        XCTAssertEqual(transport.processPending(), 0)
        XCTAssertEqual(seen, [])
        XCTAssertEqual(try readyMarker(paths), before)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: paths.outbox.path), ["ready.json"])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: paths.inbox.path), [])
    }

    func testOversizedCommandFileIsRejectedWithoutRunningIt() throws {
        let paths = AgentPaths(root: root)
        var seen: [String] = []
        let transport = AgentFileTransport(paths: paths) { command, n in
            seen.append(n)
            return .success(n: n, command: command.command)
        }
        try transport.start()
        defer { transport.stop() }
        let padding = String(repeating: " ", count: AgentFileTransport.maxCommandBytes)
        try Data("{\"command\":\"state\"\(padding)}".utf8).write(to: paths.inbox.appendingPathComponent("4.json"))
        try Data("{\"command\":\"state\"}".utf8).write(to: paths.inbox.appendingPathComponent("5.json"))
        XCTAssertEqual(transport.processPending(), 2)
        XCTAssertEqual(seen, ["5"])
        let big = try JSONDecoder().decode(AgentResponse.self,
                                           from: Data(contentsOf: paths.outbox.appendingPathComponent("4.json")))
        XCTAssertFalse(big.ok)
        XCTAssertTrue(big.error?.contains("larger") == true)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: paths.inbox.path), [])
    }

    func testSymlinkAndDirectoryEntriesAreNeverFollowed() throws {
        let paths = AgentPaths(root: root)
        var seen: [String] = []
        let transport = AgentFileTransport(paths: paths) { command, n in
            seen.append(n)
            return .success(n: n, command: command.command)
        }
        try transport.start()
        defer { transport.stop() }
        let target = root.appendingPathComponent("outside.json")
        try Data("{\"command\":\"state\"}".utf8).write(to: target)
        try FileManager.default.createSymbolicLink(at: paths.inbox.appendingPathComponent("3.json"), withDestinationURL: target)
        try FileManager.default.createDirectory(at: paths.inbox.appendingPathComponent("6.json"), withIntermediateDirectories: true)
        XCTAssertEqual(transport.processPending(), 0)
        XCTAssertEqual(seen, [])
        XCTAssertTrue(FileManager.default.fileExists(atPath: target.path), "the link's target is untouched")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: paths.outbox.path), ["ready.json"])
    }

    func testStartClearsLeftoversAndWritesReadyFile() throws {
        let paths = AgentPaths(root: root)
        try paths.createDirectories()
        try Data("{}".utf8).write(to: paths.inbox.appendingPathComponent("1.json"))
        try Data("{}".utf8).write(to: paths.outbox.appendingPathComponent("1.json"))
        let transport = AgentFileTransport(paths: paths) { command, n in .success(n: n, command: command.command) }
        try transport.start(readyInfo: ["sandbox": true])
        defer { transport.stop() }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: paths.inbox.path), [])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: paths.outbox.path), ["ready.json"])
    }
}

@MainActor
final class AgentBridgeSandboxTests: XCTestCase {
    private var root: URL!
    private var suites: [String] = []

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("AgentBridgeSandboxTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        for suite in suites { UserDefaults().removePersistentDomain(forName: suite) }
        try? FileManager.default.removeItem(at: root)
    }

    private func suiteName() -> String {
        let name = "AgentBridgeSandboxTests-\(UUID().uuidString)"
        suites.append(name)
        return name
    }

    private func handler(config: AgentLaunchConfig, environment: AppEnvironment, clock: AgentClock,
                         paths: AgentPaths) throws -> AgentCommandHandler {
        try paths.createDirectories()
        return AgentCommandHandler(config: config, environment: environment, clock: clock, paths: paths,
                                   window: { nil })
    }

    private func counts(_ response: AgentResponse) throws -> [String: AgentJSON] {
        guard case .object(let counts)? = response.data?["counts"] else {
            XCTFail("state has no counts")
            return [:]
        }
        return counts
    }

    private func run(_ handler: AgentCommandHandler, _ json: String, n: String = "1") throws -> AgentResponse {
        handler.handle(try AgentCommand.decoder.decode(AgentCommand.self, from: Data(json.utf8)), n: n)
    }

    func testSandboxUsesItsOwnFolderSuiteAndSilentScheduler() throws {
        let paths = AgentPaths(root: root.appendingPathComponent("agent"))
        let suite = suiteName()
        let clock = AgentClock()
        let configuration = try AgentSandbox.configuration(for: AgentLaunchConfig(sandbox: true), paths: paths,
                                                           clock: clock, suiteName: suite)
        XCTAssertEqual(configuration.storeDirectory, paths.sandboxStore)
        XCTAssertEqual(configuration.preferencesSuiteName, suite)
        let scheduler = try XCTUnwrap(configuration.reminderScheduler as? AgentSilentReminderScheduler)
        let environment = AppEnvironment(inMemory: false, configuration: configuration)
        environment.workoutReminderCoordinator.reconcile()
        XCTAssertEqual(scheduler.droppedRequestCount, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.sandboxStore.appendingPathComponent("PostureAnalysis.store").path))
    }

    func testSilentSchedulerDeniesAndDropsEverything() async {
        let scheduler = AgentSilentReminderScheduler()
        let status = await scheduler.requestAuthorization()
        XCTAssertEqual(status, .denied)
        await scheduler.replaceRequests([])
        await scheduler.removeAllPersonaRequests()
        XCTAssertEqual(scheduler.droppedRequestCount, 0)
    }

    func testNonSandboxLaunchKeepsRealLocations() throws {
        let configuration = try AgentSandbox.configuration(for: AgentLaunchConfig(), paths: AgentPaths(root: root),
                                                           clock: AgentClock())
        XCTAssertNil(configuration.storeDirectory)
        XCTAssertNil(configuration.preferencesSuiteName)
        XCTAssertNil(configuration.reminderScheduler)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }

    func testSeedStartsTheSandboxEmptyAndNeverTouchesItsSiblings() throws {
        let paths = AgentPaths(root: root.appendingPathComponent("agent"))
        try FileManager.default.createDirectory(at: paths.sandboxStore, withIntermediateDirectories: true)
        let leftover = paths.sandboxStore.appendingPathComponent("old.txt")
        try Data("x".utf8).write(to: leftover)
        let sibling = paths.root.appendingPathComponent("keep.txt")
        try Data("x".utf8).write(to: sibling)
        _ = try AgentSandbox.configuration(for: AgentLaunchConfig(sandbox: true, seed: 1), paths: paths,
                                           clock: AgentClock(), suiteName: suiteName())
        XCTAssertFalse(FileManager.default.fileExists(atPath: leftover.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: sibling.path))
    }

    func testRealStoreCountsAreIdenticalBeforeAndAfterASandboxRun() throws {
        // A stand-in for the real store, with one saved workout in it.
        let realDirectory = root.appendingPathComponent("real", isDirectory: true)
        let realSuite = suiteName()
        let real = AppEnvironment(inMemory: false, configuration: AppEnvironmentConfiguration(
            storeDirectory: realDirectory, preferencesSuiteName: realSuite))
        let repositories = try XCTUnwrap(real.repositories)
        try repositories.workoutHistory.save(WorkoutRecord(
            startedAt: Date(timeIntervalSince1970: 0), endedAt: Date(timeIntervalSince1970: 60), planID: nil,
            planName: "Real", entries: []))
        let realHandler = try handler(config: AgentLaunchConfig(), environment: real, clock: AgentClock(),
                                      paths: AgentPaths(root: root.appendingPathComponent("real-agent")))
        let before = try counts(try run(realHandler, "{\"command\":\"state\"}"))
        XCTAssertEqual(before["workouts"], .int(1))
        let realFiles = try Self.listing(of: realDirectory)

        // A sandbox run beside it: it starts empty, saves its own record, routes, and changes the clock.
        let paths = AgentPaths(root: root.appendingPathComponent("agent"))
        let clock = AgentClock()
        let config = AgentLaunchConfig(sandbox: true, seed: 3)
        let sandboxConfiguration = try AgentSandbox.configuration(for: config, paths: paths, clock: clock,
                                                                  suiteName: suiteName())
        let sandbox = AppEnvironment(inMemory: false, configuration: sandboxConfiguration)
        let sandboxHandler = try handler(config: config, environment: sandbox, clock: clock, paths: paths)
        XCTAssertEqual(try counts(try run(sandboxHandler, "{\"command\":\"state\"}"))["workouts"], .int(0))
        try sandbox.repositories?.workoutHistory.save(WorkoutRecord(
            startedAt: Date(timeIntervalSince1970: 0), endedAt: Date(timeIntervalSince1970: 60), planID: nil,
            planName: "Sandbox", entries: []))
        XCTAssertTrue(try run(sandboxHandler, "{\"command\":\"route\",\"route\":\"progress\"}").ok)
        XCTAssertTrue(try run(sandboxHandler, "{\"command\":\"setNow\",\"date\":\"2026-12-15T08:30:00Z\"}").ok)
        XCTAssertEqual(try counts(try run(sandboxHandler, "{\"command\":\"state\"}"))["workouts"], .int(1))

        let after = try counts(try run(realHandler, "{\"command\":\"state\"}"))
        XCTAssertEqual(after, before, "A sandbox run must not change the real store's record counts.")
        XCTAssertEqual(try Self.listing(of: realDirectory), realFiles)
        XCTAssertFalse(realDirectory.path.hasPrefix(paths.sandboxStore.path))
        XCTAssertEqual(realHandler.environment.router.selectedTab, .train)
    }

    func testStateReportsCountsOnlyNeverContents() throws {
        let environment = AppEnvironment(inMemory: true)
        try environment.repositories?.workoutHistory.save(WorkoutRecord(
            startedAt: Date(timeIntervalSince1970: 0), endedAt: Date(timeIntervalSince1970: 60), planID: nil,
            planName: "Private Plan Name", entries: []))
        let handler = try handler(config: AgentLaunchConfig(), environment: environment, clock: AgentClock(),
                                  paths: AgentPaths(root: root))
        let response = try run(handler, "{\"command\":\"state\"}")
        let text = String(decoding: try AgentResponse.encoder.encode(response), as: UTF8.self)
        XCTAssertFalse(text.contains("Private Plan Name"))
        XCTAssertEqual(try counts(response)["workouts"], .int(1))
    }

    func testWithoutASandboxOnlyTheSafeCommandsWork() throws {
        let environment = AppEnvironment(inMemory: true)
        let handler = try handler(config: AgentLaunchConfig(), environment: environment, clock: AgentClock(),
                                  paths: AgentPaths(root: root))
        for json in ["{\"command\":\"action\",\"action\":\"selectTab\",\"argument\":\"posture\"}",
                     "{\"command\":\"setNow\"}", "{\"command\":\"animation\"}", "{\"command\":\"story\"}"] {
            let response = try run(handler, json)
            XCTAssertFalse(response.ok, json)
            XCTAssertTrue(response.error?.contains("sandbox") == true, json)
        }
        XCTAssertEqual(environment.router.selectedTab, .train)
        XCTAssertFalse(try run(handler, "{\"command\":\"route\",\"route\":\"calibration\"}").ok)
        XCTAssertTrue(try run(handler, "{\"command\":\"route\",\"route\":\"posture\"}").ok)
        XCTAssertEqual(environment.router.selectedTab, .posture)
        for command in ["state", "audio", "frames"] {
            XCTAssertTrue(try run(handler, "{\"command\":\"\(command)\"}").ok, command)
        }
        for command in ["screenshot", "layout"] {
            let response = try run(handler, "{\"command\":\"\(command)\"}")
            XCTAssertFalse(response.ok, "no window in a unit test")
            XCTAssertEqual(response.error, "No window is on screen.")
        }
        XCTAssertFalse(try run(handler, "{\"command\":\"nonsense\"}").ok)
    }

    func testSandboxStubsAndClockCommands() throws {
        let environment = AppEnvironment(inMemory: true)
        let clock = AgentClock()
        let handler = try handler(config: AgentLaunchConfig(sandbox: true), environment: environment, clock: clock,
                                  paths: AgentPaths(root: root))
        XCTAssertEqual(try run(handler, "{\"command\":\"animation\"}").supported, false)
        XCTAssertTrue(try run(handler, "{\"command\":\"story\"}").ok, "story prints the saved state")
        XCTAssertTrue(try run(handler, "{\"command\":\"action\",\"action\":\"seedWorkout\",\"argument\":\"complete\"}").ok)
        XCTAssertEqual(try environment.repositories?.workoutHistory.list().count, 1, "a synthetic record, saved")
        XCTAssertTrue(try run(handler, "{\"command\":\"action\",\"action\":\"resetStory\"}").ok)
        XCTAssertNil(environment.storyKeeper.state.activeVisit)
        XCTAssertNotNil(environment.storyKeeper.state.playthroughStartedAt, "resetStory starts a new playthrough")
        XCTAssertNil(try run(handler, "{\"command\":\"audio\"}").supported, "audio is wired to the environment's director")
        let fixed = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-15T08:30:00Z"))
        XCTAssertTrue(try run(handler, "{\"command\":\"setNow\",\"date\":\"2026-12-15T08:30:00Z\"}").ok)
        XCTAssertEqual(clock.now(), fixed)
        XCTAssertTrue(try run(handler, "{\"command\":\"setNow\"}").ok)
        XCTAssertNil(clock.frozen)
        XCTAssertTrue(try run(handler, "{\"command\":\"action\",\"action\":\"selectTab\",\"argument\":\"progress\"}").ok)
        XCTAssertEqual(environment.router.selectedTab, .progress)
        XCTAssertTrue(try run(handler, "{\"command\":\"route\",\"route\":\"calibration\"}").ok)
        XCTAssertEqual(environment.router.presentedFullScreenRoute, .calibration)
    }

    func testWorkoutRouteNeedsASandboxAndThenOpensTheWorkout() throws {
        let environment = AppEnvironment(inMemory: true)
        let plain = try handler(config: AgentLaunchConfig(), environment: environment, clock: AgentClock(),
                                paths: AgentPaths(root: root))
        let refused = try run(plain, "{\"command\":\"route\",\"route\":\"workout\"}")
        XCTAssertFalse(refused.ok)
        XCTAssertTrue(refused.error?.contains("sandbox") == true)
        XCTAssertNil(environment.router.presentedFullScreenRoute)
        XCTAssertTrue(AgentRouteName.names.contains("workout"))

        let sandboxEnvironment = AppEnvironment(inMemory: true)
        let sandbox = try handler(config: AgentLaunchConfig(sandbox: true), environment: sandboxEnvironment,
                                  clock: AgentClock(), paths: AgentPaths(root: root))
        XCTAssertTrue(try run(sandbox, "{\"command\":\"route\",\"route\":\"workout\"}").ok)
        XCTAssertEqual(sandboxEnvironment.router.presentedFullScreenRoute,
                       .workout(exerciseID: ExerciseID(rawValue: "air_squat"), routineID: nil))
    }

    func testFoldCommandNeedsAWindowAndIsSafeWithoutASandbox() throws {
        let environment = AppEnvironment(inMemory: true)
        let handler = try handler(config: AgentLaunchConfig(), environment: environment, clock: AgentClock(),
                                  paths: AgentPaths(root: root))
        let response = try run(handler, "{\"command\":\"fold\"}")
        XCTAssertFalse(response.ok, "no window in a unit test")
        XCTAssertEqual(response.error, "No window is on screen.")
        XCTAssertEqual(response.command, "fold")
    }

    func testFoldCommandReportsTheWindowFacts() throws {
        let environment = AppEnvironment(inMemory: true)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 852))
        let handler = AgentCommandHandler(config: AgentLaunchConfig(), environment: environment, clock: AgentClock(),
                                          paths: AgentPaths(root: root), window: { window })
        let response = try run(handler, "{\"command\":\"fold\"}")
        XCTAssertTrue(response.ok)
        let data = try XCTUnwrap(response.data)
        for key in ["window", "screen", "safeArea", "gravity", "hinge", "cameras", "previews"] {
            XCTAssertNotNil(data[key], key)
        }
    }

    func testAudioReportsTheEnvironmentDirectorSnapshotSoItIsSupportedInTheRunningApp() throws {
        let environment = AppEnvironment(inMemory: true)
        let handler = try handler(config: AgentLaunchConfig(audioGain: 0.4), environment: environment,
                                  clock: AgentClock(), paths: AgentPaths(root: root))
        let response = try run(handler, "{\"command\":\"audio\"}")
        XCTAssertTrue(response.ok)
        XCTAssertNil(response.supported)
        let data = try XCTUnwrap(response.data)
        XCTAssertEqual(data["track"], .null)
        XCTAssertEqual(data["launchGain"], .double(0.4))
        XCTAssertEqual(data["sessionCategory"], .string(environment.audioDirector.snapshot.sessionCategory))
        XCTAssertEqual(data["inWorkout"], .bool(false))
        XCTAssertNotNil(data["silenceReasons"])
    }

    func testTheLaunchAudioGainReachesTheEnvironmentDirector() throws {
        let environment = AppEnvironment(inMemory: true)
        AgentBridge.applyLaunchAudio(AgentLaunchConfig(audioGain: 0), to: environment)
        XCTAssertEqual(environment.audioDirector.outputGain, 0)
        AgentBridge.applyLaunchAudio(AgentLaunchConfig(), to: environment)
        XCTAssertEqual(environment.audioDirector.outputGain, 0.15, accuracy: 1e-6)
    }

    // MARK: F3 – @AppStorage follows the sandbox suite

    func testAppStorageDefaultsAreTheSandboxSuiteNotStandard() throws {
        let key = PreferenceKey.feedbackRefreshRate
        let standardBefore = UserDefaults.standard.object(forKey: key) as? Int
        let paths = AgentPaths(root: root.appendingPathComponent("agent"))
        let suite = suiteName()
        let configuration = try AgentSandbox.configuration(for: AgentLaunchConfig(sandbox: true), paths: paths,
                                                           clock: AgentClock(), suiteName: suite)
        let environment = AppEnvironment(inMemory: false, configuration: configuration)
        XCTAssertFalse(environment.appStorageDefaults === UserDefaults.standard)
        environment.appStorageDefaults.set(77, forKey: key)
        XCTAssertEqual(UserDefaults(suiteName: suite)?.integer(forKey: key), 77)
        XCTAssertEqual(environment.preferences.feedbackRefreshRate, 77)
        XCTAssertEqual(UserDefaults.standard.object(forKey: key) as? Int, standardBefore)
    }

    func testNonSandboxAppStorageStaysOnStandardDefaults() {
        let environment = AppEnvironment(inMemory: true)
        XCTAssertTrue(environment.appStorageDefaults === UserDefaults.standard)
    }

    // MARK: F4 – assessment images stay inside the sandbox

    private func tinyImage() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
    }

    func testSandboxImagesLiveBeneathTheSandboxStoreAndNotInDocuments() throws {
        let paths = AgentPaths(root: root.appendingPathComponent("agent"))
        let configuration = try AgentSandbox.configuration(for: AgentLaunchConfig(sandbox: true), paths: paths,
                                                           clock: AgentClock(), suiteName: suiteName())
        XCTAssertEqual(configuration.imagesDirectory, paths.sandboxImages)
        XCTAssertTrue(paths.sandboxImages.path.hasPrefix(paths.sandboxStore.path + "/"))
        let environment = AppEnvironment(inMemory: false, configuration: configuration)
        let images = try XCTUnwrap(environment.repositories?.images)
        let name = "agent-test-\(UUID().uuidString).jpeg"
        let saved = try images.saveImage(tinyImage(), filename: name)
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.sandboxImages.appendingPathComponent(saved).path))
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: documents.appendingPathComponent("AssessmentImages").appendingPathComponent(saved).path))
        XCTAssertNotNil(images.loadImage(relativePath: saved))
        images.deleteImage(relativePath: saved)
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.sandboxImages.appendingPathComponent(saved).path))
    }

    func testSeedResetRemovesSandboxImages() throws {
        let paths = AgentPaths(root: root.appendingPathComponent("agent"))
        let suite = suiteName()
        let first = try AgentSandbox.configuration(for: AgentLaunchConfig(sandbox: true), paths: paths,
                                                   clock: AgentClock(), suiteName: suite)
        let images = ImageStoreAdapter(store: ImageStore(directory: try XCTUnwrap(first.imagesDirectory)))
        let saved = try images.saveImage(tinyImage())
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.sandboxImages.appendingPathComponent(saved).path))
        _ = try AgentSandbox.configuration(for: AgentLaunchConfig(sandbox: true, seed: 1), paths: paths,
                                           clock: AgentClock(), suiteName: suite)
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.sandboxImages.appendingPathComponent(saved).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.sandboxImages.path), "the folder is recreated empty")
    }

    // MARK: F5 – notification previews are silent in a sandbox

    func testSandboxNotificationPreviewNeverReachesUserNotifications() async throws {
        let paths = AgentPaths(root: root.appendingPathComponent("agent"))
        let configuration = try AgentSandbox.configuration(for: AgentLaunchConfig(sandbox: true), paths: paths,
                                                           clock: AgentClock(), suiteName: suiteName())
        XCTAssertTrue(configuration.previewScheduler is AgentSilentPreviewScheduler)
        let environment = AppEnvironment(inMemory: false, configuration: configuration)
        let preview = environment.makeNotificationPreviewViewModel()
        await preview.refreshAuthorization()
        XCTAssertEqual(preview.authorization, .denied)
        await preview.send()
        XCTAssertEqual(preview.authorization, .denied, "Send reads the silent scheduler and is refused")
        let persona = environment.makePersonaDebugViewModel()
        await persona.send()
        XCTAssertNotEqual(persona.authorization, .authorized)
        let silent = try XCTUnwrap(configuration.previewScheduler as? AgentSilentPreviewScheduler)
        XCTAssertEqual(silent.droppedRequestCount, 0, "denied, so nothing was even attempted")
        let delivered = try await silent.schedule(try XCTUnwrap(preview.preview), after: 1)
        XCTAssertEqual(delivered, "agent-sandbox.dropped")
        XCTAssertEqual(silent.droppedRequestCount, 1)
    }

    // MARK: F7 – the frozen clock reaches business dates

    func testInvitationSnoozeUsesTheEnvironmentClock() throws {
        let fixed = try XCTUnwrap(ISO8601DateFormatter().date(from: "2031-03-04T10:00:00Z"))
        let paths = AgentPaths(root: root.appendingPathComponent("agent"))
        let clock = AgentClock(frozen: fixed)
        let configuration = try AgentSandbox.configuration(for: AgentLaunchConfig(sandbox: true), paths: paths,
                                                           clock: clock, suiteName: suiteName())
        let environment = AppEnvironment(inMemory: false, configuration: configuration)
        XCTAssertEqual(environment.now(), fixed)
        environment.adaptiveInvitation.evaluate(now: environment.now())
        try XCTSkipUnless(environment.adaptiveInvitation.isPresented, "an empty sandbox should offer calibration")
        environment.adaptiveInvitation.notNow()
        let snoozed = try XCTUnwrap(environment.preferences.adaptiveInvitationSnoozedUntil)
        XCTAssertEqual(snoozed.timeIntervalSince(fixed), TimeInterval(AdaptiveInvitationPolicy.snoozeDays * 86_400),
                       accuracy: 1)
    }

    func testBusinessDateConsumersReadTheEnvironmentClockNotDate() throws {
        let appDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for relative in ["App/AppShellView.swift", "Features/WorkoutCamera/WorkoutCoachView.swift"] {
            let text = try String(contentsOf: appDirectory.appendingPathComponent(relative), encoding: .utf8)
            // The one allowed Date() is the @State placeholder that onAppear replaces with the app's clock.
            let uses = text.components(separatedBy: "Date()").count - 1
            XCTAssertLessThanOrEqual(uses, relative.hasSuffix("WorkoutCoachView.swift") ? 1 : 0, relative)
        }
        let shell = try String(contentsOf: appDirectory.appendingPathComponent("App/AppShellView.swift"), encoding: .utf8)
        XCTAssertTrue(shell.contains("evaluate(now: environment.now())"))
        let coach = try String(contentsOf: appDirectory.appendingPathComponent("Features/WorkoutCamera/WorkoutCoachView.swift"),
                               encoding: .utf8)
        XCTAssertTrue(coach.contains("endedAt: appNow"))
        XCTAssertTrue(coach.contains("startedAt = appNow()"))
    }

    // MARK: F6 – the helper script never evaluates counter-file contents

    func testAppScriptValidatesItsCounterBeforeArithmetic() throws {
        let repositoryRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let script = try String(contentsOf: repositoryRoot.appendingPathComponent("scripts/agent/app.sh"), encoding: .utf8)
        XCTAssertFalse(script.contains("n=\"$(cat \"$counter\")\""), "the raw counter must not reach $((…))")
        XCTAssertTrue(script.contains("^[0-9]{1,9}$"))
        XCTAssertTrue(script.contains("chmod 700 \"$work_root\""))
    }

    private static func listing(of directory: URL) throws -> [String] {
        let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)
        return (enumerator?.allObjects as? [URL] ?? []).map { $0.path.replacingOccurrences(of: directory.path, with: "") }.sorted()
    }
}

@MainActor
final class AgentBridgeLaunchTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("AgentBridgeLaunchTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testNoRequestMeansTheBridgeIsDisabled() {
        guard case .disabled = AgentBridge.startIfRequested(environmentVariables: [:], paths: AgentPaths(root: root)) else {
            return XCTFail("expected .disabled")
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }

    func testMalformedRequestIsAFailureNotARealDataLaunch() {
        let outcome = AgentBridge.startIfRequested(
            environmentVariables: [AgentLaunchConfig.environmentKey: "{not json"], paths: AgentPaths(root: root))
        guard case .failed(let message) = outcome else { return XCTFail("expected .failed") }
        XCTAssertFalse(message.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }

    func testSandboxSetupFailureIsAFailureNotARealDataLaunch() throws {
        // The agent folder's parent is a regular file, so the sandbox folder cannot be created.
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let blocker = root.appendingPathComponent("blocker")
        try Data("x".utf8).write(to: blocker)
        let paths = AgentPaths(root: blocker.appendingPathComponent("agent"))
        let outcome = AgentBridge.startIfRequested(
            environmentVariables: [AgentLaunchConfig.environmentKey: "{\"sandbox\":true,\"seed\":1}"], paths: paths)
        guard case .failed(let message) = outcome else { return XCTFail("expected .failed, not a started environment") }
        XCTAssertTrue(message.contains("no data was opened"))
    }
}
#endif
