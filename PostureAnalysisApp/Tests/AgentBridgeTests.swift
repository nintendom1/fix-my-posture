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
        XCTAssertEqual(try run(handler, "{\"command\":\"story\"}").supported, false)
        XCTAssertEqual(try run(handler, "{\"command\":\"audio\"}").supported, false)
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

    func testAudioReportsTheDirectorSnapshotWhenOneIsRegistered() throws {
        let environment = AppEnvironment(inMemory: true)
        let handler = try handler(config: AgentLaunchConfig(), environment: environment, clock: AgentClock(),
                                  paths: AgentPaths(root: root))
        AgentCommandHandler.audioSnapshot = { ["track": "none"] }
        defer { AgentCommandHandler.audioSnapshot = nil }
        let response = try run(handler, "{\"command\":\"audio\"}")
        XCTAssertNil(response.supported)
        XCTAssertEqual(response.data?["track"], "none")
    }

    private static func listing(of directory: URL) throws -> [String] {
        let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)
        return (enumerator?.allObjects as? [URL] ?? []).map { $0.path.replacingOccurrences(of: directory.path, with: "") }.sorted()
    }
}
#endif
