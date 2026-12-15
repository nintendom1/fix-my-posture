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

    /// Handles every waiting command in numeric order and returns how many it answered.
    @discardableResult
    func processPending() -> Int {
        let urls = (try? FileManager.default.contentsOfDirectory(at: paths.inbox, includingPropertiesForKeys: nil)) ?? []
        let commands = urls.filter { $0.pathExtension == "json" }.sorted { lhs, rhs in
            let left = Int(lhs.deletingPathExtension().lastPathComponent) ?? Int.max
            let right = Int(rhs.deletingPathExtension().lastPathComponent) ?? Int.max
            return left == right ? lhs.lastPathComponent < rhs.lastPathComponent : left < right
        }
        for url in commands {
            let n = url.deletingPathExtension().lastPathComponent
            let data = try? Data(contentsOf: url)
            // Remove first, so a command that crashes the handler is not replayed on the next launch.
            try? FileManager.default.removeItem(at: url)
            let response: AgentResponse
            if let data, let command = try? AgentCommand.decoder.decode(AgentCommand.self, from: data) {
                response = handler(command, n)
            } else {
                response = .failure(n: n, command: "unknown", "The command file is not valid JSON with a \"command\" key.")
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
