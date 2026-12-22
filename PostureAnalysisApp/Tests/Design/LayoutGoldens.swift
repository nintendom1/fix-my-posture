import Foundation
import XCTest
@testable import PostureAnalysisApp

/// The recorded positions of the design anchors on ordinary iPhones, in `LayoutGoldens.json`. Layout work for other
/// window shapes must leave them alone. To record a change on purpose, run `LayoutGoldenTests` with
/// `TEST_RUNNER_FMP_RECORD_LAYOUT=1` and review the JSON diff.
enum LayoutGoldens {
    typealias Frames = [String: [Double]]

    static let boxTolerance: CGFloat = 0.5
    /// Text is measured with the system font, which may differ slightly between iOS versions.
    static let textTolerance: CGFloat = 2
    private static let textAnchors: Set<String> = [
        "train.title", "train.hero.title", "train.hero.subtitle", "train.hero.lastDone", "train.cycleDay",
        "train.quickStart.title", "train.quickStart.all", "camera.title", "camera.stateLabel", "camera.repCount"
    ]

    private static let file = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().appendingPathComponent("LayoutGoldens.json")

    /// What a run does with the goldens. Recording never happens on CI, where it would turn a moved anchor into a pass.
    enum Mode: Equatable {
        case compare, record, recordingRefused
    }

    /// `FMP_CI` is set by `scripts/validate.sh` as `TEST_RUNNER_FMP_CI`, because Xcode forwards only prefixed variables.
    static func mode(environment: [String: String]) -> Mode {
        guard environment["FMP_RECORD_LAYOUT"] == "1" else { return .compare }
        let onCI = environment["FMP_CI"] == "1" || environment["CI"] != nil || environment["GITHUB_ACTIONS"] != nil
        return onCI ? .recordingRefused : .record
    }

    static var mode: Mode { mode(environment: ProcessInfo.processInfo.environment) }

    /// Compares every recorded anchor. New anchors are allowed; a recorded one that is missing fails.
    static func check(_ anchors: [String: CGRect], key: String, screen: CGSize,
                      file: StaticString = #filePath, line: UInt = #line) throws {
        let bounds = CGRect(origin: .zero, size: screen)
        // A lazy row off screen may or may not have been laid out, and the compact header is hidden until Home scrolls.
        let visible = anchors.filter {
            !$0.key.hasPrefix("component.") && !$0.key.hasPrefix("train.compactBar") && $0.value.intersects(bounds)
        }
        switch mode {
        case .recordingRefused:
            XCTFail("Layout recording is not allowed on CI. Unset FMP_RECORD_LAYOUT.", file: file, line: line)
            return
        case .record:
            try record(visible, key: key)
            return
        case .compare:
            break
        }
        let expected = try XCTUnwrap(load()[key], "No recorded layout for \(key)", file: file, line: line)
        XCTAssertFalse(expected.isEmpty, key, file: file, line: line)
        for (name, values) in expected.sorted(by: { $0.key < $1.key }) {
            guard let frame = anchors[name] else {
                XCTFail("\(key): \(name) is missing", file: file, line: line)
                continue
            }
            let tolerance = textAnchors.contains(name) ? textTolerance : boxTolerance
            let actual = [frame.minX, frame.minY, frame.width, frame.height]
            for (index, part) in ["x", "y", "width", "height"].enumerated() {
                XCTAssertEqual(actual[index], CGFloat(values[index]), accuracy: tolerance,
                               "\(key): \(name) \(part)", file: file, line: line)
            }
        }
    }

    private static func load() throws -> [String: Frames] {
        try JSONDecoder().decode([String: Frames].self, from: Data(contentsOf: file))
    }

    private static func record(_ anchors: [String: CGRect], key: String) throws {
        var all = (try? load()) ?? [:]
        all[key] = anchors.mapValues { frame in
            [frame.minX, frame.minY, frame.width, frame.height].map { (Double($0) * 100).rounded() / 100 }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        // One anchor per line, so a diff names what moved.
        let lines = try all.sorted { $0.key < $1.key }.map { key, frames in
            let rows = try frames.sorted { $0.key < $1.key }.map { name, values in
                "    \"\(name)\": \(String(decoding: try encoder.encode(values), as: UTF8.self))"
            }
            return "  \"\(key)\": {\n\(rows.joined(separator: ",\n"))\n  }"
        }
        try Data("{\n\(lines.joined(separator: ",\n"))\n}\n".utf8).write(to: file, options: .atomic)
    }
}
