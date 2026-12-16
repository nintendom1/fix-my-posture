import XCTest

/// Proves from the source tree that no bridge code can compile into a Release build. It reads files, so it does not
/// need the bridge itself and runs in every configuration.
final class AgentBridgeReleaseSafetyTests: XCTestCase {
    private static let appDirectory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
    private static let bridgeDirectory = appDirectory.appendingPathComponent("AgentBridge", isDirectory: true)

    /// Names that exist only inside the bridge.
    private static let bridgeSymbols = [
        "AgentBridge", "AgentLaunchConfig", "AgentCommandHandler", "AgentFileTransport", "AgentSandbox",
        "AgentSilentReminderScheduler", "AgentOverridesModifier", "AgentClock", "AgentPaths", "AgentWindowCapture",
        "AgentLayoutCollector", "AgentFrameMonitor", "AgentSilentPreviewScheduler", "AgentMotion"
    ]

    func testEveryBridgeFileIsWhollyInsideIfDebug() throws {
        let files = try Self.swiftFiles(in: Self.bridgeDirectory)
        XCTAssertFalse(files.isEmpty, "No bridge files found at \(Self.bridgeDirectory.path)")
        for file in files {
            let lines = try Self.lines(of: file)
            XCTAssertEqual(lines.first, "#if DEBUG", "\(file.lastPathComponent) must start with #if DEBUG")
            XCTAssertEqual(lines.last, "#endif", "\(file.lastPathComponent) must end with #endif")
            var depth = 0
            for (index, line) in lines.enumerated() {
                if line.hasPrefix("#if") { depth += 1 }
                if line.hasPrefix("#endif") { depth -= 1 }
                if index < lines.count - 1 {
                    XCTAssertGreaterThan(depth, 0, "\(file.lastPathComponent) leaves #if DEBUG early at line \(index + 1)")
                }
                if line == "#else" && depth == 1 {
                    XCTFail("\(file.lastPathComponent) must not have a Release branch at line \(index + 1)")
                }
            }
            XCTAssertEqual(depth, 0, "\(file.lastPathComponent) has unbalanced #if/#endif")
        }
    }

    func testNoCodeOutsideTheBridgeNamesABridgeSymbolOutsideIfDebug() throws {
        var checked = 0
        for file in try Self.swiftFiles(in: Self.appDirectory)
        where !file.path.hasPrefix(Self.bridgeDirectory.path) && !file.path.contains("/Tests/") {
            checked += 1
            for (number, line) in try Self.releaseLines(of: file) {
                for symbol in Self.bridgeSymbols where line.contains(symbol) {
                    XCTFail("\(file.lastPathComponent):\(number) names \(symbol) outside #if DEBUG")
                }
            }
        }
        XCTAssertGreaterThan(checked, 100, "The scan found too few app files; the path is probably wrong.")
    }

    func testEntryPointStartsTheBridgeOnlyInsideIfDebug() throws {
        let entry = Self.appDirectory.appendingPathComponent("PostureAnalysisApp.swift")
        let text = try String(contentsOf: entry, encoding: .utf8)
        XCTAssertTrue(text.contains("AgentBridge.startIfRequested"))
        XCTAssertTrue(try Self.releaseLines(of: entry).allSatisfy { !$0.text.contains("Agent") })
    }

    func testReleaseLineScannerTreatsElseBranchesAsRelease() {
        let source = """
        let a = 1
        #if DEBUG
        let debugOnly = AgentBridge.shared
        #else
        let releaseSide = AgentBridge.shared
        #endif
        #if os(iOS)
        let nested = 2
        #endif
        """
        let released = Self.releaseLines(in: source)
        XCTAssertEqual(released.map(\.number), [1, 5, 8])
        XCTAssertEqual(released.filter { $0.text.contains("AgentBridge") }.map(\.number), [5])
    }

    // MARK: scanning

    private static func swiftFiles(in directory: URL) throws -> [URL] {
        let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)
        return (enumerator?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }
    }

    private static func lines(of file: URL) throws -> [String] {
        try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private static func releaseLines(of file: URL) throws -> [(number: Int, text: String)] {
        releaseLines(in: try String(contentsOf: file, encoding: .utf8))
    }

    /// The lines a Release build compiles: outside any `#if DEBUG` branch. Other conditions inherit their parent.
    private static func releaseLines(in source: String) -> [(number: Int, text: String)] {
        // Each open #if remembers whether its parent was Debug-only and whether the current branch is.
        var stack: [(parentIsDebug: Bool, isDebug: Bool)] = []
        var result: [(Int, String)] = []
        for (index, raw) in source.components(separatedBy: "\n").enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#if") {
                let parent = stack.last?.isDebug ?? false
                stack.append((parent, parent || line.replacingOccurrences(of: " ", with: "") == "#ifDEBUG"))
                continue
            }
            if line.hasPrefix("#else") || line.hasPrefix("#elseif") {
                // The other side of #if DEBUG is Release; any other condition keeps its parent's status.
                if let top = stack.popLast() { stack.append((top.parentIsDebug, top.parentIsDebug)) }
                continue
            }
            if line.hasPrefix("#endif") {
                _ = stack.popLast()
                continue
            }
            if !(stack.last?.isDebug ?? false) { result.append((index + 1, line)) }
        }
        return result.map { (number: $0.0, text: $0.1) }
    }
}
