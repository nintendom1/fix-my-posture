import Foundation
import XCTest
@testable import StoryCheck

/// F1. Runs the built command on a made-up repository.
final class CommandTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("story-check-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func write(_ input: StoryInput) throws {
        let resources = root.appendingPathComponent("PostureAnalysisApp/Resources")
        func put(_ path: String, _ data: Data) throws {
            let url = resources.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url)
        }
        try put("Story/story.json", input.story)
        for (name, text) in input.scenes { try put("Story/scenes/\(name)", Data(text.utf8)) }
        for (set, faces) in input.faces {
            for face in faces { try put("Art/Sprites/\(set)/face-\(face).png", Data()) }
        }
        try put("Music/music-map.json", Data(#"{"tracks": {}, "storyMoods": {}}"#.utf8))
    }

    /// The command's exit status and output. It is killed, failing the test, if it never ends.
    private func runCommand() throws -> (status: Int32, output: String) {
        let command = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appendingPathComponent("story-check")
        let process = Process()
        process.executableURL = command
        process.arguments = [root.path]
        let log = root.appendingPathComponent("output.txt")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        process.standardOutput = handle
        let ended = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in ended.signal() }
        try process.run()
        if ended.wait(timeout: .now() + 60) == .timedOut {
            process.terminate()
            process.waitUntilExit()
            XCTFail("story-check never ended")
        }
        return (process.terminationStatus, String(decoding: try Data(contentsOf: log), as: UTF8.self))
    }

    private func loopingFirstRun(before: String = "") -> StoryInput {
        let tests = StoryCheckerTests()
        return tests.story(["first-run.scene": tests.scene(
            "first-run", "intro", before + "[workout]  #fr-1\n== again\nRound.  #fr-2\n-> again  #fr-3")])
    }

    func testALoopingStoryEndsWithStatusOneAndNoTable() throws {
        try write(loopingFirstRun())
        let result = try runCommand()
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.output.contains("The scene loops here and never ends."), result.output)
        XCTAssertTrue(result.output.contains("No simulation: the story has errors."), result.output)
    }

    /// Past the fact budget the checker does not walk the scene, so the simulator has to notice the loop itself.
    func testALoopTheCheckerDidNotWalkStillEndsWithStatusOne() throws {
        try write(loopingFirstRun(before: StoryCheckerTests.overBudget(prefix: "fr")))
        let result = try runCommand()
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.output.contains("first-run never ends in the simulation."), result.output)
    }
}
