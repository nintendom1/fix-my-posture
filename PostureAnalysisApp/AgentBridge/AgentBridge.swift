#if DEBUG
import SwiftUI

/// Starts the DEBUG test interface when `FMP_AGENT` is set. Without it the app launches exactly as usual.
@MainActor
final class AgentBridge {
    private(set) static var shared: AgentBridge?

    let config: AgentLaunchConfig
    let handler: AgentCommandHandler
    let transport: AgentFileTransport

    private init(config: AgentLaunchConfig, handler: AgentCommandHandler, transport: AgentFileTransport) {
        self.config = config
        self.handler = handler
        self.transport = transport
    }

    /// Builds the app environment for the launch config and starts polling. Returns nil when the bridge is off.
    static func startIfRequested(
        environmentVariables: [String: String] = ProcessInfo.processInfo.environment,
        paths: AgentPaths = .live
    ) -> AppEnvironment? {
        let parsed: AgentLaunchConfig?
        do {
            parsed = try AgentLaunchConfig.parse(environmentVariables[AgentLaunchConfig.environmentKey])
        } catch {
            NSLog("AgentBridge: FMP_AGENT is not valid JSON (\(error)); starting without the bridge.")
            return nil
        }
        guard let config = parsed else { return nil }
        do {
            let clock = AgentClock(frozen: config.now)
            let configuration = try AgentSandbox.configuration(for: config, paths: paths, clock: clock)
            let environment = AppEnvironment(inMemory: false, configuration: configuration)
            let handler = AgentCommandHandler(config: config, environment: environment, clock: clock, paths: paths)
            let transport = AgentFileTransport(paths: paths) { [handler] command, n in handler.handle(command, n: n) }
            try transport.start(readyInfo: ["sandbox": .bool(config.sandbox)])
            handler.frames.start()
            shared = AgentBridge(config: config, handler: handler, transport: transport)
            if let name = config.route { openLaunchRoute(name, handler: handler) }
            return environment
        } catch {
            NSLog("AgentBridge: could not start (\(error)); starting without the bridge.")
            return nil
        }
    }

    /// Opens the launch route once the first screen is up. A route that needs a sandbox is skipped without one.
    private static func openLaunchRoute(_ name: String, handler: AgentCommandHandler) {
        guard let parsed = AgentRouteName.parse(name), !parsed.needsSandbox || handler.config.sandbox else {
            NSLog("AgentBridge: launch route \"\(name)\" ignored.")
            return
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 600_000_000)
            handler.apply(parsed.target)
        }
    }
}

enum AgentTextSize {
    static func dynamicTypeSize(named name: String) -> DynamicTypeSize? {
        switch name {
        case "xSmall": return .xSmall
        case "small": return .small
        case "medium": return .medium
        case "large": return .large
        case "xLarge": return .xLarge
        case "xxLarge": return .xxLarge
        case "xxxLarge": return .xxxLarge
        case "accessibility1": return .accessibility1
        case "accessibility2": return .accessibility2
        case "accessibility3": return .accessibility3
        case "accessibility4": return .accessibility4
        case "accessibility5": return .accessibility5
        default: return nil
        }
    }
}

/// Applies the launch config's text size and reduced-motion request to the root view.
struct AgentOverridesModifier: ViewModifier {
    @Environment(\.dynamicTypeSize) private var systemSize

    @MainActor
    func body(content: Content) -> some View {
        let config = AgentBridge.shared?.config
        let size = config?.textSize.flatMap(AgentTextSize.dynamicTypeSize(named:))
        let reduce = config?.reduceMotion ?? false
        content
            .dynamicTypeSize(size ?? systemSize)
            .transaction { transaction in
                if reduce { transaction.disablesAnimations = true }
            }
    }
}
#endif
