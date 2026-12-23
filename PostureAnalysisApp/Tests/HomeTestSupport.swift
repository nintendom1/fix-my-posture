import SwiftUI
import UIKit
import XCTest
@testable import PostureAnalysisApp

/// Writes review PNGs to `<worktree>/build/agents/p06/snapshots`, found from this file's own path.
enum HomeSnapshotOutput {
    static func directory(file: String = #filePath) -> URL {
        URL(fileURLWithPath: file)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("build/agents/p06/snapshots", isDirectory: true)
    }

    /// Only when pictures are asked for (`scripts/orchestrate/pictures.sh`).
    @MainActor
    @discardableResult
    static func write(_ image: UIImage?, name: String) -> URL? {
        guard SnapshotHost.wantsPictures, let image else { return nil }
        let directory = directory()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent("\(name).png")
            try image.pngData()?.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}

extension CGRect {
    /// True when the two frames share area, ignoring a hairline of rounding.
    func overlapsInterior(of other: CGRect, tolerance: CGFloat = 0.5) -> Bool {
        insetBy(dx: tolerance, dy: tolerance).intersects(other.insetBy(dx: tolerance, dy: tolerance))
    }
}
