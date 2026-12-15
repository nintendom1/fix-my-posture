import XCTest
@testable import StoryProgress

final class FileStoryStoreTests: XCTestCase {
    private func sampleState(_ extraDays: Int = 1) -> StoryState {
        var s = Fx.started(2027, 1, 10)
        for day in 10..<(10 + extraDays) {
            s = Fx.save("w\(day)", startedAt: Fx.date(2027, 1, day, 18), s)
        }
        return s
    }

    private func siblings(of url: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path).sorted()
    }

    func testMissingFileLoadsNothingWithoutReconcile() throws {
        let store = FileStoryStore(url: Fx.tempURL())
        let r = try store.load()
        XCTAssertNil(r.state)
        XCTAssertFalse(r.needsReconcile)
    }

    func testSaveThenLoadRoundTrips() throws {
        let store = FileStoryStore(url: Fx.tempURL())
        let s = sampleState(2)
        try store.save(s)
        let r = try store.load()
        XCTAssertEqual(r.state, s)
        XCTAssertFalse(r.needsReconcile)
    }

    func testSecondSaveKeepsThePreviousCopy() throws {
        let url = Fx.tempURL()
        let store = FileStoryStore(url: url)
        let first = sampleState(1)
        let second = sampleState(3)
        try store.save(first)
        try store.save(second)
        let previous = try JSONDecoder().decode(StoryState.self, from: Data(contentsOf: store.previousURL))
        XCTAssertEqual(previous, first)
        XCTAssertEqual(try store.load().state, second)
    }

    func testCorruptFileRecoveryMovesItAsideAndLoadsThePreviousCopy() throws {
        let url = Fx.tempURL()
        let stamp = Date(timeIntervalSince1970: 1_800_000_000)
        let store = FileStoryStore(url: url, clock: { stamp })
        let first = sampleState(1)
        try store.save(first)
        try store.save(sampleState(3))
        try Data("{ not json".utf8).write(to: url)

        let r = try store.load()
        XCTAssertEqual(r.state, first)
        XCTAssertTrue(r.needsReconcile)
        XCTAssertTrue(try siblings(of: url).contains("story.json.corrupt-1800000000"))
        // The recovered state is the main file again, and it now loads cleanly.
        let again = try store.load()
        XCTAssertEqual(again.state, first)
        XCTAssertFalse(again.needsReconcile)
    }

    func testCorruptFileWithNoPreviousCopyStartsFreshAndAsksForReconcile() throws {
        let url = Fx.tempURL()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("garbage".utf8).write(to: url)
        let store = FileStoryStore(url: url, clock: { Date(timeIntervalSince1970: 42) })
        let r = try store.load()
        XCTAssertNil(r.state)
        XCTAssertTrue(r.needsReconcile)
        XCTAssertTrue(try siblings(of: url).contains("story.json.corrupt-42"))
    }

    func testSavingNeverOverwritesAGoodPreviousCopyWithACorruptFile() throws {
        let url = Fx.tempURL()
        let store = FileStoryStore(url: url)
        let first = sampleState(1)
        try store.save(first)
        try store.save(sampleState(2))
        try Data("broken".utf8).write(to: url)
        try store.save(sampleState(4))
        let previous = try JSONDecoder().decode(StoryState.self, from: Data(contentsOf: store.previousURL))
        XCTAssertEqual(previous, first)
    }
}
