import Foundation

public struct StoryLoadResult: Equatable, Sendable {
    /// Nil when nothing readable exists, so the app starts from `StoryState()`.
    public var state: StoryState?
    /// True when the main file was unreadable or missing its copy: call `StoryProgress.reconcile` with every
    /// saved workout before trusting the loaded state.
    public var needsReconcile: Bool

    public init(state: StoryState?, needsReconcile: Bool) {
        self.state = state
        self.needsReconcile = needsReconcile
    }
}

public protocol StoryStore: Sendable {
    func load() throws -> StoryLoadResult
    func save(_ state: StoryState) throws
}

/// JSON file store. Writes atomically, keeps the previous copy as `<name>.previous`, and moves an unreadable
/// file aside as `<name>.corrupt-<unix seconds from the injected clock>` before falling back to the previous copy.
public struct FileStoryStore: StoryStore {
    public let url: URL
    private let clock: @Sendable () -> Date

    public init(url: URL, clock: @escaping @Sendable () -> Date = { Date() }) {
        self.url = url
        self.clock = clock
    }

    public var previousURL: URL {
        url.deletingLastPathComponent().appendingPathComponent(url.lastPathComponent + ".previous")
    }

    public func load() throws -> StoryLoadResult {
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            if let state = Self.readState(at: url) {
                return StoryLoadResult(state: state, needsReconcile: false)
            }
            try moveAside()
            return StoryLoadResult(state: try restorePrevious(), needsReconcile: true)
        }
        if let restored = try restorePrevious() {
            return StoryLoadResult(state: restored, needsReconcile: true)
        }
        return StoryLoadResult(state: nil, needsReconcile: false)
    }

    public func save(_ state: StoryState) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: url.path), Self.readState(at: url) != nil {
            let existing = try Data(contentsOf: url)
            try existing.write(to: previousURL, options: .atomic)
        }
        try Self.encoder.encode(state).write(to: url, options: .atomic)
    }

    // MARK: Helpers

    private func moveAside() throws {
        let stamp = Int(clock().timeIntervalSince1970)
        let aside = url.deletingLastPathComponent()
            .appendingPathComponent(url.lastPathComponent + ".corrupt-\(stamp)")
        let fm = FileManager.default
        if fm.fileExists(atPath: aside.path) { try fm.removeItem(at: aside) }
        try fm.moveItem(at: url, to: aside)
    }

    /// Reads the previous copy and, when valid, writes it back as the main file.
    private func restorePrevious() throws -> StoryState? {
        guard let state = Self.readState(at: previousURL) else { return nil }
        try Self.encoder.encode(state).write(to: url, options: .atomic)
        return state
    }

    private static func readState(at url: URL) -> StoryState? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(StoryState.self, from: data)
    }

    private static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .prettyPrinted]
        return e
    }
}
