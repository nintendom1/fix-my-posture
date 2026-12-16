import Foundation
import XCTest

final class PackageBoundaryTests: XCTestCase {
    func testEveryNarrativeSourceImportsOnlyFoundation() throws {
        let packageDirectory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sourcesRoot = packageDirectory.appendingPathComponent("Sources")
        let targets = try FileManager.default.contentsOfDirectory(atPath: sourcesRoot.path)
            .filter { !$0.hasPrefix(".") }
            .sorted()
        XCTAssertEqual(targets, ["Narrative", "narrative-tool"], "A new source target needs an explicit Foundation import rule here.")

        // The command-line tool may also import the library it wraps.
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sourcesRoot, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty, "No sources found under \(sourcesRoot.path)")
        for file in files {
            let imports = try String(contentsOf: file, encoding: .utf8)
                .split(separator: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.hasPrefix("import ") || ($0.hasPrefix("@") && $0.contains(" import ")) }
                .compactMap { $0.components(separatedBy: "import ").last?.trimmingCharacters(in: .whitespaces) }
            for module in imports {
                if module == "Narrative", file.path.contains("/narrative-tool/") { continue }
                XCTAssertEqual(module, "Foundation", "\(file.lastPathComponent): import \(module)")
            }
        }
    }

    func testAppProjectLinksTheStoryPackages() throws {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let project = repositoryRoot.appendingPathComponent("PostureAnalysisApp.xcodeproj/project.pbxproj")
        let contents = try String(contentsOf: project, encoding: .utf8)
        // The story player links both packages (package 13); they stay Foundation-only (see the import test above).
        XCTAssertTrue(contents.contains("Packages/Narrative"), "The story player links the Narrative package.")
        XCTAssertTrue(contents.contains("Packages/StoryProgress"), "The story player links the StoryProgress package.")
    }
}
