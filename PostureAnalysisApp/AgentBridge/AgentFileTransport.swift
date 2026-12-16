#if DEBUG
import Foundation

/// Polls `inbox/<n>.json`, answers into `outbox/<n>.json`. No network and no second app: the tooling reaches these
/// folders through `simctl` or `devicectl device copy`.
@MainActor
final class AgentFileTransport {
    typealias Handler = (AgentCommand, String) -> AgentResponse

    private let paths: AgentPaths
    private let handler: Handler
    private var timer: Timer?

    init(paths: AgentPaths, handler: @escaping Handler) {
        self.paths = paths
        self.handler = handler
    }

    /// Clears leftovers from an earlier launch, then polls four times a second.
    func start(readyInfo: [String: AgentJSON] = [:]) throws {
        try paths.createDirectories()
        for directory in [paths.inbox, paths.outbox] {
            for url in (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [] {
                try? FileManager.default.removeItem(at: url)
            }
        }
        try write(readyInfo.merging(["ready": .bool(true), "pid": .int(Int(ProcessInfo.processInfo.processIdentifier))],
                                    uniquingKeysWith: { first, _ in first }),
                  to: paths.outbox.appendingPathComponent("ready.json"))
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { _ = self?.processPending() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// The largest command file the bridge reads. Real commands are a few hundred bytes.
    static let maxCommandBytes = 64 * 1024

    /// A canonical command number: decimal digits, no sign, no leading zeros, at most nine digits. Names such as
    /// `ready` (reserved for the transport's own marker) or `007` are not commands.
    static func commandNumber(forFileName name: String) -> Int? {
        let bytes = Array(name.utf8)
        guard name.hasSuffix(".json") else { return nil }
        let stem = bytes.dropLast(5)
        guard (1...9).contains(stem.count), stem.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }) else { return nil }
        if stem.count > 1 && stem.first == 0x30 { return nil }
        return Int(String(decoding: stem, as: UTF8.self))
    }

    private enum ReadOutcome {
        case data(Data)
        case tooLarge
        case unreadable
    }

    /// Reads at most `maxCommandBytes + 1` bytes from a regular file, never following a symlink.
    private static func readBounded(_ url: URL) -> ReadOutcome {
        let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard descriptor >= 0 else { return .unreadable }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var info = stat()
        guard fstat(descriptor, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else { return .unreadable }
        if info.st_size > off_t(maxCommandBytes) { return .tooLarge }
        guard let data = try? handle.read(upToCount: maxCommandBytes + 1) else { return .unreadable }
        return data.count > maxCommandBytes ? .tooLarge : .data(data)
    }

    /// Handles every waiting command in numeric order and returns how many it answered. Files that are not canonical
    /// numbered `.json` regular files are deleted without an answer.
    @discardableResult
    func processPending() -> Int {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: paths.inbox, includingPropertiesForKeys: keys)) ?? []
        var commands: [(number: Int, url: URL)] = []
        for url in urls {
            let values = try? url.resourceValues(forKeys: Set(keys))
            if let number = Self.commandNumber(forFileName: url.lastPathComponent),
               values?.isSymbolicLink != true, values?.isRegularFile == true {
                commands.append((number, url))
            } else if url.pathExtension != "tmp" {
                try? FileManager.default.removeItem(at: url)
            }
        }
        commands.sort { $0.number < $1.number }
        for (number, url) in commands {
            let n = String(number)
            let outcome = Self.readBounded(url)
            // Remove first, so a command that crashes the handler is not replayed on the next launch.
            try? FileManager.default.removeItem(at: url)
            let response: AgentResponse
            switch outcome {
            case .data(let data):
                if let command = try? AgentCommand.decoder.decode(AgentCommand.self, from: data) {
                    response = handler(command, n)
                } else {
                    response = .failure(n: n, command: "unknown", "The command file is not valid JSON with a \"command\" key.")
                }
            case .tooLarge:
                response = .failure(n: n, command: "unknown", "The command file is larger than \(Self.maxCommandBytes) bytes.")
            case .unreadable:
                response = .failure(n: n, command: "unknown", "The command file is not a readable regular file.")
            }
            try? write(response, to: paths.outbox.appendingPathComponent("\(n).json"))
        }
        return commands.count
    }

    private func write(_ response: AgentResponse, to url: URL) throws {
        try AgentResponse.encoder.encode(response).write(to: url, options: .atomic)
    }

    private func write(_ object: [String: AgentJSON], to url: URL) throws {
        try AgentResponse.encoder.encode(object).write(to: url, options: .atomic)
    }
}
#endif
