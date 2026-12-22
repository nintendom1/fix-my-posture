#if DEBUG
import SwiftUI
import UIKit

/// Maps the bridge's route names to app routes. Names that could save data are sandbox-only.
enum AgentRouteName {
    enum Target: Equatable {
        case tab(AppTab)
        case route(AppRoute)
        case root
        case dismiss
        /// Opens the Continue Story overlay on Home.
        case continueStory
        /// Closes the Continue Story overlay.
        case closeStory
    }

    static func parse(_ name: String) -> (target: Target, needsSandbox: Bool)? {
        switch name {
        case "root": return (.root, false)
        case "dismiss": return (.dismiss, false)
        case "continueStory": return (.continueStory, false)
        case "closeStory": return (.closeStory, false)
        case "train": return (.tab(.train), false)
        case "home": return (.tab(.train), false)
        case "routines": return (.tab(.routines), false)
        case "progress": return (.tab(.progress), false)
        case "posture": return (.tab(.posture), false)
        case "library": return (.route(.library), false)
        case "history": return (.route(.history), false)
        case "postureHistory": return (.route(.postureHistory), false)
        case "settings": return (.route(.settings), false)
        // These can start a session, a calibration or the camera, so the real data stays out of reach.
        case "calibration": return (.route(.calibration), true)
        case "livePostureCheck": return (.route(.livePostureCheck), true)
        case "workout":
            return (.route(.workout(exerciseID: ExerciseID(rawValue: "air_squat"), routineID: nil)), true)
        default: return nil
        }
    }

    static let names = ["root", "dismiss", "continueStory", "closeStory", "train", "home", "routines", "progress", "posture", "library", "history",
                        "postureHistory", "settings", "calibration", "livePostureCheck", "workout"]
}

/// Runs one command against the live app. Everything it reads is a count or a screen fact, never record contents.
@MainActor
final class AgentCommandHandler {
    let config: AgentLaunchConfig
    let environment: AppEnvironment
    let clock: AgentClock
    let paths: AgentPaths
    let frames: AgentFrameMonitor
    private let window: () -> UIWindow?
    private let foldProbe = AgentFoldProbe()

    private static let sandboxRequired = ["action", "animation", "story", "setNow"]

    init(config: AgentLaunchConfig, environment: AppEnvironment, clock: AgentClock, paths: AgentPaths,
         frames: AgentFrameMonitor? = nil, window: (() -> UIWindow?)? = nil) {
        self.config = config
        self.environment = environment
        self.clock = clock
        self.paths = paths
        self.frames = frames ?? AgentFrameMonitor()
        self.window = window ?? { AgentWindowCapture.keyWindow }
    }

    func handle(_ command: AgentCommand, n: String) -> AgentResponse {
        let name = command.command
        if Self.sandboxRequired.contains(name), !config.sandbox {
            return .failure(n: n, command: name,
                            "The \(name) command needs a sandbox. Relaunch with FMP_AGENT {\"sandbox\":true}.")
        }
        switch name {
        case "state": return state(n: n)
        case "screenshot": return screenshot(n: n)
        case "route": return route(command, n: n)
        case "action": return action(command, n: n)
        case "layout": return layout(n: n)
        case "fold": return fold(command, n: n)
        case "animation":
            return .unsupported(n: n, command: name, note: "Animation timelines are not wired yet.")
        case "story": return .success(n: n, command: name, data: storyData())
        case "setNow": return setNow(command, n: n)
        case "audio": return audio(n: n)
        case "frames": return framesReply(command, n: n)
        default: return .failure(n: n, command: name, "Unknown command \"\(name)\".")
        }
    }

    // MARK: state

    private func state(n: String) -> AgentResponse {
        let router = environment.router
        var paths: [String: AgentJSON] = [:]
        for tab in AppTab.allCases {
            paths[tab.rawValue] = .array(router.path(for: tab).map { .string(String(describing: $0)) })
        }
        paths[AppTab.settings.rawValue] = .array(router.settingsPath.map { .string(String(describing: $0)) })
        var data: [String: AgentJSON] = [
            "sandbox": .bool(config.sandbox),
            "tab": .string(router.selectedTab.rawValue),
            "paths": .object(paths),
            "fullScreen": router.presentedFullScreenRoute.map { .string(String(describing: $0)) } ?? .null,
            "storyOpen": .bool(router.isStoryOpen),
            "opening": .string(String(describing: environment.opening.phase).prefix(7).description),
            "openingActive": .bool(environment.opening.isActive),
            "now": .string(ISO8601DateFormatter().string(from: clock.now())),
            "clockFrozen": .bool(clock.frozen != nil),
            "reduceMotion": .bool(config.reduceMotion),
            "skipOpening": .bool(config.skipOpening),
            "textSize": config.textSize.map { .string($0) } ?? .null,
            "audioGain": .double(config.audioGain),
            "persistenceError": environment.persistenceError.map { .string($0) } ?? .null,
            "counts": .object(recordCounts())
        ]
        if let seed = config.seed { data["seed"] = .int(seed) }
        if router.isStoryOpen {
            let story = environment.story
            data["story"] = .object([
                "scene": story.currentSceneID.map { .string($0) } ?? .null,
                "node": story.model?.currentNode.map { .string($0) } ?? .null,
                "phase": .string(story.rating != nil ? "rating" : story.model?.phaseName ?? "none"),
                "problem": story.problem.map { .string($0) } ?? .null
            ])
        }
        return .success(n: n, command: "state", data: data)
    }

    /// The saved story, as dates, counts and ids of synthetic or story data; never workout contents.
    private func storyData() -> [String: AgentJSON] {
        let keeper = environment.storyKeeper
        let state = keeper.state
        let home = keeper.homeSnapshot(asOf: clock.now())
        let visit: AgentJSON = state.activeVisit.map { visit in
            .object([
                "scene": .string(visit.sceneID),
                "node": visit.node.map { .string($0) } ?? .null,
                "result": visit.result.map { .string($0.rawValue) } ?? .null,
                "hasWorkout": .bool(visit.workoutID != nil)
            ])
        } ?? .null
        return [
            "introDone": .bool(state.introDone),
            "cycle": .int(home.cycleNumber),
            "day": .int(home.dayNumber),
            "dots": .array(home.creditedDays.map { .bool($0) }),
            "score": state.currentCycle.map { .int($0.score) } ?? .null,
            "betweenWeeks": .bool(home.isBetweenWeeks),
            "companionPresent": .bool(home.isCompanionPresent),
            "todayDone": .bool(home.isTodayDone),
            "daySevenUnlocked": .bool(state.daySevenUnlocked),
            "pendingWipe": .bool(state.pendingWipe),
            "seenScenes": .array(state.seenSceneIDs.sorted().map { .string($0) }),
            "ratedWeeks": .array(state.ratedCycleNumbers.sorted().map { .int($0) }),
            "archivedWeeks": .array(state.archivedCycles.map { cycle in
                .object([
                    "number": .int(cycle.number), "score": .int(cycle.score),
                    "grade": cycle.grade.map { .string($0) } ?? .null
                ])
            }),
            "unusedToday": .int(keeper.unusedWorkoutsToday().count),
            "visit": visit
        ]
    }

    /// Counts only. A count that cannot be read is reported as null, never as an empty store.
    func recordCounts() -> [String: AgentJSON] {
        guard let repositories = environment.repositories else {
            return ["workouts": .null, "routines": .null, "assessments": .null]
        }
        return [
            "workouts": (try? repositories.workoutHistory.list().count).map { .int($0) } ?? .null,
            "routines": (try? repositories.routines.list().count).map { .int($0) } ?? .null,
            "assessments": (try? repositories.assessments.list().count).map { .int($0) } ?? .null
        ]
    }

    // MARK: screen

    private func screenshot(n: String) -> AgentResponse {
        guard let window = window() else { return .failure(n: n, command: "screenshot", "No window is on screen.") }
        guard let png = AgentWindowCapture.png(of: window) else {
            return .failure(n: n, command: "screenshot", "The window could not be captured.")
        }
        let file = "\(n).png"
        do {
            try png.write(to: paths.outbox.appendingPathComponent(file), options: .atomic)
        } catch {
            return .failure(n: n, command: "screenshot", "Could not write the PNG: \(error.localizedDescription)")
        }
        let data: [String: AgentJSON] = [
            "width": .double(Double(window.bounds.width)), "height": .double(Double(window.bounds.height)),
            "scale": .double(Double(window.screen.scale)), "bytes": .int(png.count)
        ]
        return .success(n: n, command: "screenshot", data: data, files: [file])
    }

    private func layout(n: String) -> AgentResponse {
        guard let window = window() else { return .failure(n: n, command: "layout", "No window is on screen.") }
        let report = AgentLayoutReport.analyze(AgentLayoutCollector.collect(in: window))
        return .success(n: n, command: "layout", data: report.json)
    }

    /// `argument` (`portrait`, `left` or `right`) also asks the window to turn first.
    private func fold(_ command: AgentCommand, n: String) -> AgentResponse {
        guard let window = window() else { return .failure(n: n, command: "fold", "No window is on screen.") }
        switch command.argument {
        case "portrait": foldProbe.turn(to: .portrait, window: window)
        case "left": foldProbe.turn(to: .landscapeLeft, window: window)
        case "right": foldProbe.turn(to: .landscapeRight, window: window)
        default: break
        }
        return .success(n: n, command: "fold", data: foldProbe.report(window: window))
    }

    // MARK: navigation

    private func route(_ command: AgentCommand, n: String) -> AgentResponse {
        guard let name = command.route else {
            return .failure(n: n, command: "route", "Pass \"route\": one of \(AgentRouteName.names.joined(separator: ", ")).")
        }
        guard let parsed = AgentRouteName.parse(name) else {
            return .failure(n: n, command: "route",
                            "Unknown route \"\(name)\". Use one of \(AgentRouteName.names.joined(separator: ", ")).")
        }
        if parsed.needsSandbox, !config.sandbox {
            return .failure(n: n, command: "route", "The \(name) route needs a sandbox, because it can save data.")
        }
        apply(parsed.target)
        return state(n: n).with(command: "route")
    }

    func apply(_ target: AgentRouteName.Target) {
        let router = environment.router
        switch target {
        case .tab(let tab):
            router.dismissFullScreen()
            router.selectedTab = tab
            router.popToRoot(tab)
        case .route(let route): router.open(route)
        case .root: router.showTrainRoot()
        case .dismiss: router.dismissFullScreen()
        case .continueStory:
            router.dismissFullScreen()
            router.selectedTab = .train
            router.setPath([], for: .train)
            router.openStory()
        case .closeStory: router.closeStory()
        }
    }

    private func action(_ command: AgentCommand, n: String) -> AgentResponse {
        let router = environment.router
        switch command.action {
        case "selectTab":
            guard let raw = command.argument, let tab = AppTab(rawValue: raw) else {
                return .failure(n: n, command: "action", "selectTab needs an argument: train, routines, progress, posture or settings.")
            }
            router.select(tab)
        case "popToRoot":
            guard let raw = command.argument, let tab = AppTab(rawValue: raw) else {
                return .failure(n: n, command: "action", "popToRoot needs a tab argument.")
            }
            router.popToRoot(tab)
        case "dismissFullScreen":
            router.dismissFullScreen()
        case "continueStory":
            apply(.continueStory)
        case "closeStory":
            router.closeStory()
        case "skipOpening":
            environment.opening.skip()
        case "openScene":
            guard let scene = command.argument, !scene.isEmpty else {
                return .failure(n: n, command: "action", "openScene needs the scene id as its argument, such as first-run.")
            }
            router.closeStory()
            router.dismissFullScreen()
            router.selectedTab = .train
            router.setPath([], for: .train)
            router.openStory(scene: scene)
        case "resetStory":
            environment.storyKeeper.resetStory()
        case "storyAdvance":
            // Finishes typing the line, then moves to the next one.
            environment.story.model?.revealAll()
            environment.story.model?.advance()
        case "storySkip":
            environment.story.model?.skip()
        case "storyWorkout":
            guard let raw = command.argument, let choice = StoryWorkoutChoice(rawValue: raw) else {
                return .failure(n: n, command: "action", "storyWorkout needs complete, rough or notToday.")
            }
            environment.story.chooseWorkout(choice)
        case "storyRatingContinue":
            environment.story.continueAfterRating()
        case "seedWorkout":
            // A made-up direct-training workout, saved through history and the story like a real one.
            guard let raw = command.argument, let choice = StoryWorkoutChoice(rawValue: raw), choice != .notToday else {
                return .failure(n: n, command: "action", "seedWorkout needs complete or rough.")
            }
            guard let repositories = environment.repositories else {
                return .failure(n: n, command: "action", "seedWorkout needs persistence.")
            }
            let record = StoryHost.syntheticRecord(rough: choice == .rough, startedAt: clock.now())
            do {
                try WorkoutHistorySaver.save(record, using: repositories.workoutHistory,
                                             preferences: environment.preferences)
            } catch {
                return .failure(n: n, command: "action", "Could not save: \(error.localizedDescription)")
            }
            environment.storyKeeper.workoutSaved(StoryWorkoutFacts(record: record))
        default:
            return .failure(n: n, command: "action",
                            "Unknown action. Use selectTab, popToRoot, dismissFullScreen, continueStory, closeStory, openScene, resetStory, storyAdvance, storySkip, storyWorkout, storyRatingContinue, seedWorkout or skipOpening.")
        }
        return state(n: n).with(command: "action")
    }

    private func setNow(_ command: AgentCommand, n: String) -> AgentResponse {
        clock.set(command.date)
        environment.storyKeeper.tick()
        environment.story.refreshVisit()
        return state(n: n).with(command: "setNow")
    }

    // MARK: audio and frames

    private func audio(n: String) -> AgentResponse {
        return .success(n: n, command: "audio", data: Self.audioData(environment.audioDirector.snapshot, gain: config.audioGain))
    }

    /// The director's snapshot as bridge JSON: track, level, session, silence reasons and the last error.
    static func audioData(_ snapshot: AudioDirectorSnapshot, gain: Double) -> [String: AgentJSON] {
        [
            "track": snapshot.currentTrack.map(AgentJSON.string) ?? .null,
            "area": snapshot.area.map(AgentJSON.string) ?? .null,
            "level": .double(Double(snapshot.level)),
            "sessionCategory": .string(snapshot.sessionCategory),
            "silenceReasons": .array(snapshot.silenceReasons.map(AgentJSON.string)),
            "engineRunning": .bool(snapshot.isEngineRunning),
            "inWorkout": .bool(snapshot.isInWorkout),
            "lastError": snapshot.lastError.map(AgentJSON.string) ?? .null,
            "launchGain": .double(gain)
        ]
    }

    private func framesReply(_ command: AgentCommand, n: String) -> AgentResponse {
        frames.start()
        if command.argument == "reset" { frames.reset() }
        let data: [String: AgentJSON] = [
            "totalFrames": .int(frames.totalFrames), "droppedFrames": .int(frames.droppedFrames),
            "seconds": .double(Date().timeIntervalSince(frames.startedAt))
        ]
        return .success(n: n, command: "frames", data: data)
    }
}

private extension AgentResponse {
    func with(command: String) -> AgentResponse {
        var copy = self
        copy.command = command
        return copy
    }
}
#endif
