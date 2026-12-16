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

    /// What a launch turned out to be. A requested bridge that cannot start is a failure, never a normal launch:
    /// the app must not fall back to the user's real data when a sandbox was asked for.
    enum LaunchOutcome {
        /// `FMP_AGENT` is absent: launch as usual.
        case disabled
        case started(AppEnvironment)
        /// The request was present but setup failed; show this message and do not open any real data.
        case failed(String)
    }

    /// Builds the app environment for the launch config and starts polling.
    static func startIfRequested(
        environmentVariables: [String: String] = ProcessInfo.processInfo.environment,
        paths: AgentPaths = .live
    ) -> LaunchOutcome {
        let parsed: AgentLaunchConfig?
        do {
            parsed = try AgentLaunchConfig.parse(environmentVariables[AgentLaunchConfig.environmentKey])
        } catch {
            NSLog("AgentBridge: FMP_AGENT is not valid JSON (\(error)).")
            return .failed("FMP_AGENT is not valid JSON, so the test bridge did not start. Nothing was opened. (\(error))")
        }
        guard let config = parsed else { return .disabled }
        do {
            let clock = AgentClock(frozen: config.now)
            let configuration = try AgentSandbox.configuration(for: config, paths: paths, clock: clock)
            let environment = AppEnvironment(inMemory: false, configuration: configuration)
            applyLaunchAudio(config, to: environment)
            let handler = AgentCommandHandler(config: config, environment: environment, clock: clock, paths: paths)
            let transport = AgentFileTransport(paths: paths) { [handler] command, n in handler.handle(command, n: n) }
            try transport.start(readyInfo: ["sandbox": .bool(config.sandbox)])
            handler.frames.start()
            shared = AgentBridge(config: config, handler: handler, transport: transport)
            if let name = config.route { openLaunchRoute(name, handler: handler) }
            return .started(environment)
        } catch {
            NSLog("AgentBridge: could not start (\(error)).")
            return .failed("The test bridge could not start, so no data was opened. (\(error))")
        }
    }

    /// The launch's audio gain (never saved) scales every sound the director makes.
    static func applyLaunchAudio(_ config: AgentLaunchConfig, to environment: AppEnvironment) {
        environment.audioDirector.outputGain = Float(config.audioGain)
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

enum AgentMotion {
    /// Reduced motion when the launch asked for it or the system setting is on; the system value is never lowered.
    static func reduceMotion(requested: Bool, system: Bool) -> Bool { requested || system }
}

/// Applies the launch config's text size and reduced-motion request to the root view.
struct AgentOverridesModifier: ViewModifier {
    @Environment(\.dynamicTypeSize) private var systemSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    @MainActor
    func body(content: Content) -> some View {
        let config = AgentBridge.shared?.config
        let size = config?.textSize.flatMap(AgentTextSize.dynamicTypeSize(named:))
        let reduce = AgentMotion.reduceMotion(requested: config?.reduceMotion ?? false, system: systemReduceMotion)
        content
            .dynamicTypeSize(size ?? systemSize)
            .environment(\.reduceMotionRequest, reduce)
            .transaction { transaction in
                if reduce { transaction.disablesAnimations = true }
            }
    }
}
#endif
