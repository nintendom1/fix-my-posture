import Foundation
import XCTest
@testable import StoryCheck

final class ShippedStoryCheckTests: XCTestCase {
    private var packageDirectory: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private func shipped() throws -> StoryCheckResult {
        let root = packageDirectory.deletingLastPathComponent().deletingLastPathComponent()
        return StoryChecker.check(try XCTUnwrap(StoryInput.repository(at: root)))
    }

    func testTheShippedStoryPasses() throws {
        XCTAssertEqual(try shipped().problems, [])
    }

    func testTheSimulationFollowsTheShippedStoryTheSameWayEveryTime() throws {
        let result = try shipped()
        let script = try XCTUnwrap(result.script)
        var endless = Set<String>()
        let cells = StorySimulator.personas.map { StorySimulator.run($0, script: script, endless: &endless) }
        XCTAssertEqual(endless, [])
        let daily = cells[0], misses = cells[1], no = cells[2], resets = cells[3]
        XCTAssertEqual(daily[0], "first-run train")
        XCTAssertEqual(daily[6], "daily day-7 train → S 7/7")
        XCTAssertEqual(misses[1], "-")
        XCTAssertEqual(misses[6], "- → B 3/7")
        XCTAssertEqual(misses[7], "-", "A week is graded once, even when the app stays closed.")
        XCTAssertEqual(misses[8], "wipe-first train")
        XCTAssertEqual(misses[15], "wipe-again train")
        XCTAssertEqual(no[6], "daily no → no grade 0/7")
        XCTAssertEqual(no[7], "wipe-first no")
        XCTAssertEqual(resets[3], "reset, first-run train")
        XCTAssertEqual(StorySimulator.table(result)?.text, StorySimulator.table(try shipped())?.text)
    }

    func testEverySourceImportsOnlyFoundationAndTheStoryPackages() throws {
        let sources = packageDirectory.appendingPathComponent("Sources")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty)
        for file in files {
            let imports = try String(contentsOf: file, encoding: .utf8)
                .split(separator: "\n")
                .filter { $0.hasPrefix("import ") }
                .map { String($0.dropFirst(7)) }
            XCTAssertEqual(Set(imports).subtracting(["Foundation", "Narrative", "StoryProgress", "StoryCheck"]), [], file.lastPathComponent)
        }
    }
}
