import Narrative
import StoryProgress
import SwiftUI
@testable import PostureAnalysisApp

/// What one render recorded, for turning a state's manifest into requirements in window coordinates.
struct AuditContext {
    let fixture: PostureFixture
    let records: [String: DesignAnchorRecord]
    let layouts: [String: Any]
    var isAccessibilitySize = false

    /// A layout's rectangles are relative to the view it was made for: its container anchor.
    func origin(_ container: String) -> CGPoint { records[container]?.frame.origin ?? .zero }
    func size(_ container: String) -> CGSize { records[container]?.frame.size ?? .zero }
}

/// One screen state of the matrix: how to draw it in a posture, and which anchors it must show.
struct ScreenState {
    let screen: String
    let state: String
    let variant: String
    let sizes: [DynamicTypeSize]
    /// Her picture, whose cut edge the pixel check of rule R5 looks behind.
    var art: String?
    var colorScheme: ColorScheme = .light
    /// The screen eases into place, so the audit waits until nothing on it moves.
    var eases = false
    /// Drawn scrolled to the end, for what a lazy grid does not draw at rest.
    var scrollsToEnd = false
    /// Drawn scrolled until this anchor is near the window's top.
    var scrollsTo: String?
    let make: @MainActor (PostureFixture, DynamicTypeSize) throws -> AnyView
    let required: (AuditContext) -> [AuditRequirement]

    var key: String { "\(screen)-\(state)-\(variant)" }
}

enum DuoAuditManifest {
    static let large: [DynamicTypeSize] = [.large, .accessibility5]
    static let standardOnly: [DynamicTypeSize] = [.large]

    // MARK: Long strings, computed from the app's own content

    static var longestExercise: ExerciseDefinition {
        ExerciseCatalog.all.max { $0.displayName.count < $1.displayName.count } ?? ShoulderPressExercise.definition()
    }

    /// The longest line any scene says, from the bundled `.scene` files.
    static var longestLine: String {
        guard let content = StoryContent.bundled() else { return "" }
        var longest = ""
        for scene in content.script.script.scenes {
            for node in scene.nodes {
                switch node {
                case .line(_, _, _, let text, _):
                    if text.count > longest.count { longest = text }
                case .random(_, _, _, let texts):
                    for text in texts where text.count > longest.count { longest = text }
                default:
                    break
                }
            }
        }
        return longest
    }

    // MARK: Story

    private static func sceneJSON(speech: String, narration: String) -> String {
        func quoted(_ text: String) -> String {
            let data = (try? JSONEncoder().encode(text)) ?? Data("\"\"".utf8)
            return String(decoding: data, as: UTF8.self)
        }
        return """
        {"id": "audit", "kind": "intro", "order": 0, "title": "Audit", "entry": "a1",
         "nodes": [
          {"type": "stage", "id": "a1", "backdrop": {"visible": true, "focus": 1, "scale": 1.05},
           "sprite": {"visible": true, "expression": "smile", "scale": 1}},
          {"type": "line", "id": "a2", "speaker": "companion", "expression": "smile", "text": \(quoted(speech))},
          {"type": "line", "id": "a3", "text": \(quoted(narration))},
          {"type": "workout", "id": "a4"},
          {"type": "end", "id": "a5"}
         ]}
        """
    }

    @MainActor
    static func storyModel(state: String, long: Bool) throws -> StoryPlayerModel {
        let speech = long ? longestLine : "“Hi there.”"
        let narration = long ? longestLine : "The gym is quiet this early."
        guard let content = StoryContent.make(
            sceneData: ["audit.json": Data(sceneJSON(speech: speech, narration: narration).utf8)],
            storyData: Data(#"{"order": ["audit"], "grades": [{"letter": "S", "minimumScore": 7}], "placeholder": true, "speakerNames": {"me": "Me", "companion": null}}"#.utf8))
        else { throw AuditError.content }
        let model = StoryPlayerModel(script: content.script, speakerNames: content.speakerNames, storyWorkouts: 5,
                                     seed: 3)
        model.revealsInstantly = true
        switch state {
        case "line":
            model.resume(scene: "audit", node: "a2", picks: [:], result: nil)
        case "narration":
            model.resume(scene: "audit", node: "a3", picks: [:], result: nil)
        case "failed":
            model.resume(scene: "audit", node: "a2", picks: [:], result: nil)
            model.resume(scene: "gone", node: nil, picks: [:], result: nil)
        default:
            model.resume(scene: "audit", node: "a3", picks: [:], result: nil)
            model.revealAll()
            _ = model.tap()
        }
        model.revealAll()
        return model
    }

    enum AuditError: Error { case content }

    static let routines = (0..<3).map { StoryWorkoutEntry(title: "Routine \($0 + 1)", option: .routine(UUID())) }

    @MainActor
    static func chooser(page: StoryWorkoutChooser.Page, longName: Bool, count: Int = 3) -> StoryWorkoutChooser {
        let exercises = (longName ? [longestExercise.displayName] : [])
            + ["Shoulder Press", "Hammer Curl", "Air Squat"] + (4...30).map { "Exercise \($0)" }
        return StoryWorkoutChooser(
            today: StoryWorkoutEntry(title: "Today's Session", option: .todaySession),
            routines: routines,
            exercises: exercises.prefix(count).map { StoryWorkoutEntry(title: $0, option: .routine(UUID())) },
            page: page, onLaunch: { _ in }, onNotToday: {})
    }

    @MainActor
    static func storyScreen(_ model: StoryPlayerModel, page: StoryWorkoutChooser.Page = .root,
                            longName: Bool = false, count: Int = 3) -> AnyView {
        AnyView(GeometryReader { proxy in
            ZStack {
                RePhaseColors.porcelain.ignoresSafeArea()
                StoryPlayerView(model: model, safeInsets: proxy.safeAreaInsets, onClose: {}) {
                    chooser(page: page, longName: longName, count: count)
                }
                .ignoresSafeArea()
                // The sheet at its height at once, never on its way there.
                .environment(\.reduceMotionRequest, true)
            }
        })
    }

    static func story() -> [ScreenState] {
        var states: [ScreenState] = []
        for (state, variants) in [("line", ["base", "long"]), ("narration", ["base", "long"]),
                                  ("chooserRoot", ["base"]), ("chooserList", ["base", "longName"]),
                                  ("failed", ["base"])] {
            for variant in variants {
                let page: StoryWorkoutChooser.Page = state == "chooserList" ? (variant == "longName" ? .quickStart : .routines)
                                                                            : .root
                states.append(ScreenState(
                    screen: "story", state: state, variant: variant, sizes: large, art: "story.sprite",
                    make: { _, _ in
                        let model = try storyModel(state: state, long: variant == "long")
                        return storyScreen(model, page: page, longName: variant == "longName")
                    },
                    required: { storyRequired($0, state: state) }))
            }
        }
        return states
    }

    /// The controls' slots: a column top down or a laptop's row 20 pt below the fold, where each keeps its place at the
    /// chooser; or a row on `sheet`'s top edge with Close first and the rest against its trailing end.
    static func storyControlSlots(_ layout: StoryLayout, sheet: CGRect, fold: CGRect?,
                                  ids: [String]) -> [String: CGRect] {
        let all = ["story.close", "story.auto", "story.speed", "story.history", "story.skip"]
        let box = layout.controls, side = StoryLayout.controlsHeight
        var result: [String: CGRect] = [:]
        if layout.controlsAxis == .vertical {
            for (index, id) in all.enumerated() where ids.contains(id) {
                result[id] = CGRect(x: box.minX, y: box.minY + CGFloat(index) * (side + layout.columnGap),
                                    width: side, height: side)
            }
        } else {
            let y = fold.map { $0.maxY + 20 } ?? sheet.minY - 8 - side
            result[all[0]] = CGRect(x: box.minX, y: y, width: side, height: side)
            for (index, id) in (fold == nil ? ids : all).dropFirst().reversed().enumerated() where ids.contains(id) {
                result[id] = CGRect(x: box.maxX - side - CGFloat(index) * (side + 10), y: y, width: side, height: side)
            }
        }
        return result
    }

    /// The x-span the sheet must cover, from the hardware and not from the layout: the window less the strip, or when
    /// wide from a margin right of the fold to the strip.
    static func storySheetSpan(_ chrome: WindowChrome) -> ClosedRange<CGFloat> {
        let beside = chrome.beside
        if case .wide = chrome.shape, let fold = chrome.divisions.first?.frame {
            return fold.maxX + StoryLayout.margin...beside.maxX
        }
        return beside.minX...beside.maxX
    }

    static func storyRequired(_ context: AuditContext, state: String) -> [AuditRequirement] {
        var required = [AuditRequirement(id: "story.container", role: .container)]
        guard let layout = context.layouts["story"] as? StoryLayout else {
            return required + [AuditRequirement(id: "story.layout", role: .other)]
        }
        let origin = context.origin("story.container")
        func window(_ rect: CGRect) -> CGRect { rect.offsetBy(dx: origin.x, dy: origin.y) }
        let chrome = context.fixture.chrome
        let reads = state == "line" || state == "narration"
        var fold: CGRect?
        if case .laptop(let band) = chrome.shape { fold = band }
        // The chooser's height is its content's; everything else about the sheet is planned.
        let height = context.records["story.choices"]?.frame.height ?? 0
        let sheet = reads ? layout.panel : layout.panel(choicesHeight: height)
        required.append(AuditRequirement(id: "story.panel", role: .panel, planned: window(sheet),
                                         bottomSurface: storySheetSpan(chrome), bottomEdge: fold?.minY))
        let ids = reads ? ["story.close", "story.auto", "story.speed", "story.history", "story.skip"]
                        : ["story.close", "story.history"]
        let slots = storyControlSlots(layout, sheet: sheet, fold: fold, ids: ids)
        for id in ids {
            required.append(AuditRequirement(id: id, role: .control, planned: slots[id].map(window), dock: true,
                                             clearOf: ["story.panel"] + (reads ? [] : ["story.choices"])))
        }
        // She is hidden, and lowered, in a scene that failed before it began.
        var sprite: CGRect?
        if state != "failed", let art = RePhaseArt.image(at: RePhaseArt.spriteBaseURL(.full))?.size {
            let aspect = art.width / art.height
            sprite = layout.spriteFrame(aspect: aspect)
                .offsetBy(dx: 0, dy: -layout.spriteRise(aspect: aspect, over: sheet))
        }
        required.append(AuditRequirement(id: "story.sprite", role: .art, planned: sprite.map(window),
                                         optional: state == "failed"))
        // A laptop's last line stays up beside the chooser.
        if reads || fold != nil {
            // A scene that failed before its first line has none to keep.
            let isGone = state == "failed"
            required.append(AuditRequirement(id: "story.dialogue", role: .panel, planned: window(layout.text),
                                             optional: isGone))
            required.append(AuditRequirement(id: "story.line", role: .text, optional: isGone))
        }
        if reads { return required }
        if fold != nil {
            required.append(AuditRequirement(id: "story.flatHalf", role: .panel, bottomSurface: storySheetSpan(chrome)))
        }
        required.append(AuditRequirement(id: "story.choices", role: .panel, planned: window(layout.choices(height: height))))
        if state == "failed" {
            required.append(AuditRequirement(id: "story.problem", role: .card))
            required.append(AuditRequirement(id: "story.problem.close", role: .control))
            return required
        }
        required.append(AuditRequirement(id: "story.workout.title", role: .text))
        let buttons = state == "chooserRoot" ? ["today", "routines", "quickStart", "notToday", "neverMind"]
                                             : ["entry0", "entry1", "entry2"]
        if state != "chooserRoot" {
            required.append(AuditRequirement(id: "story.workout.back", role: .control))
            // The second Back, in the strip right under Close.
            if chrome.strip != nil {
                let slot = storyControlSlots(layout, sheet: sheet, fold: fold, ids: ["story.auto"])["story.auto"]
                required.append(AuditRequirement(id: "story.back", role: .control, planned: slot.map(window), dock: true,
                                                 clearOf: ["story.panel", "story.choices", "story.close", "story.history"]))
            }
        }
        for button in buttons {
            required.append(AuditRequirement(id: "story.workout.\(button)", role: .control))
            required.append(AuditRequirement(id: "story.workout.\(button).label", role: .text))
        }
        return required
    }

    // MARK: Story rating

    static func rating() -> [ScreenState] {
        [ScreenState(screen: "rating", state: "rating", variant: "base", sizes: large, make: { _, _ in
            let keys = (1...7).map { "2026-11-0\($0)" }
            let week = ArchivedCycle(number: 1, dayKeys: keys, creditedDayKeys: Array(keys.prefix(5)), score: 5,
                                     grade: "B")
            guard let rating = StoryProgress.weekRating(
                cycleNumber: 1, state: StoryState(archivedCycles: [week]),
                now: Date(timeIntervalSince1970: 1_800_000_000), calendar: Calendar(identifier: .gregorian),
                config: .placeholderDefault) else { throw AuditError.content }
            let highlights = [StoryHighlight(exerciseID: "a", exerciseName: "Plank Hold", setSummary: "45 s",
                                             kind: .record)]
            return AnyView(GeometryReader { proxy in
                StoryRatingView(rating: rating, highlights: highlights) {}
                    .safeAreaPadding(.top, proxy.safeAreaInsets.top)
                    .safeAreaPadding(.bottom, proxy.safeAreaInsets.bottom)
                    .safeAreaPadding(.leading, proxy.safeAreaInsets.leading)
                    .safeAreaPadding(.trailing, proxy.safeAreaInsets.trailing)
                    .ignoresSafeArea()
                    .environment(\.reduceMotionRequest, true)
            })
        }, required: { context in
            var required = [AuditRequirement(id: "rating.letter", role: .text),
                            AuditRequirement(id: "rating.days", role: .text),
                            AuditRequirement(id: "rating.dots", role: .card),
                            AuditRequirement(id: "rating.row.0", role: .text, composite: true)]
            required += ["kind", "name", "summary"].map { AuditRequirement(id: "rating.row.0.\($0)", role: .text) }
            // Continue stands on a laptop's flat half; elsewhere the card itself is tapped.
            if case .laptop = context.fixture.chrome.shape {
                required.append(AuditRequirement(id: "rating.continue", role: .control))
            }
            return required
        })]
    }

    // MARK: Tab bar

    /// The native buttons of the shell's tab bar, which every tab root draws.
    static var tabBar: [AuditRequirement] {
        AppTab.allCases.indices.map { index in
            var requirement = AuditRequirement(id: "tabBar.tab\(index)", role: .control)
            requirement.isSystemBar = true
            return requirement
        }
    }

    // MARK: Home

    static func home() -> [ScreenState] {
        [ScreenState(screen: "home", state: "root", variant: "base", sizes: large, art: "train.hero.sprite",
                     eases: true, make: { _, _ in
            var present = TrainHomeFixtures.designWithToday
            present.story = StoryHomeState(cycle: 1, day: 3, filledDays: 2)
            return AnyView(TrainHomeFixtures.tabView(present))
        }, required: { context in
            // In a tent the hero is low and she is large, so the day strip must not cross her.
            var dots = AuditRequirement(id: "train.cycleDots", role: .other)
            dots.clearOfArt = context.fixture.name.hasPrefix("tent")
            // The bare controls are optional: which of them Home draws follows the fixture's session.
            // The Quick Start tiles sit in a lazy grid below the fold, which draws none of them at rest.
            let optional = ["train.hero.cta", "train.hero.primary", "train.hero.alternative", "train.hero.pickAnother",
                            "train.hero.create", "train.lastWorkout"]
                + (0..<TrainHomeFixtures.designWithToday.exercises.count).map { "train.quickStart.tile\($0)" }
            let controls = ["train.hero.continue", "train.quickStart.all"]
            return controls.map { AuditRequirement(id: $0, role: .control) }
                + optional.map { AuditRequirement(id: $0, role: .control, optional: true) }
                + [AuditRequirement(id: "train.container", role: .container),
             AuditRequirement(id: "train.title", role: .text),
             AuditRequirement(id: "train.hero.sprite", role: .art),
             AuditRequirement(id: "train.cycleDay", role: .text), dots]
                + tabBar
        })] + quickStart
    }

    /// Home scrolled to its end, where the Quick Start tiles are, and at the largest text, where they stand in one tall
    /// column, scrolled to each tile in turn.
    private static var quickStart: [ScreenState] {
        let count = TrainHomeFixtures.designWithToday.exercises.count
        func state(tile shown: Int?) -> ScreenState {
            var state = ScreenState(
                screen: "home", state: "quickStart", variant: shown.map { "tile\($0)" } ?? "base",
                sizes: shown == nil ? large : [.accessibility5], eases: true,
                make: { _, _ in AnyView(TrainHomeFixtures.tabView(TrainHomeFixtures.designWithToday)) },
                required: { context in
                    let tiles = (0..<count).flatMap { index in
                        let id = "train.quickStart.tile\(index)"
                        let optional = shown.map { $0 != index } ?? (context.isAccessibilitySize && index < count - 1)
                        return [AuditRequirement(id: id, role: .control, optional: optional),
                                AuditRequirement(id: "\(id).name", role: .text, optional: optional),
                                AuditRequirement(id: "\(id).target", role: .text, optional: optional)]
                    }
                    let others = ["train.hero.continue", "train.hero.cta", "train.hero.primary",
                                  "train.hero.alternative", "train.hero.pickAnother", "train.hero.create",
                                  "train.quickStart.all"]
                        .map { AuditRequirement(id: $0, role: .control, optional: true) }
                        + [AuditRequirement(id: "train.lastWorkout", role: .control, optional: shown != nil)]
                    return (tiles + others).map {
                        var requirement = $0
                        requirement.mayScrollPast = true
                        return requirement
                    } + tabBar
                })
            if let shown { state.scrollsTo = "train.quickStart.tile\(shown)" } else { state.scrollsToEnd = true }
            return state
        }
        return [state(tile: nil)] + (0..<count).map { state(tile: $0) }
    }

    // MARK: Workout

    @MainActor
    private static func inWindow(_ content: AnyView, chrome: WindowChrome) -> some View {
        let size = chrome.size, insets = chrome.safeInsets
        return content
            .frame(width: size.width - insets.leading - insets.trailing, height: size.height - insets.top - insets.bottom)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .offset(x: insets.leading, y: insets.top)
            .ignoresSafeArea()
    }

    @MainActor
    private static func card(_ state: String, layout: WorkoutHUDLayout) -> AnyView? {
        switch state {
        case "effort":
            return AnyView(EffortCardView(state: EffortCardState(id: UUID(), unit: .reps, setCount: 1, amount: 8),
                                          showsVoiceHint: true, onAdjust: { _ in }, onRate: { _ in }, onSkip: {},
                                          layout: layout))
        case "bonus":
            return AnyView(BonusOfferView(state: BonusOfferState(id: UUID(), offered: .reps(1)), showsVoiceHint: true,
                                          onAccept: {}, onDecline: {}, layout: layout))
        case "tooHard":
            return AnyView(TooHardOfferView(state: TooHardOfferState(id: UUID(), easierVersion: .init(
                name: "Wall Push-Up", amountLabel: "5 reps")), onStopHere: {}, onEasierVersion: {}, onDismiss: {},
                                            layout: layout))
        default:
            return nil
        }
    }

    static func workout() -> [ScreenState] {
        let frames = [("ready", "camera-ready"), ("active", "camera-active"), ("rest", "camera-rest-coach-muted"),
                      ("paused", "camera-paused"), ("tilt", "camera-tilt"), ("tooHard", "camera-active"),
                      // The two questions follow a finished set, so they are asked over the rest.
                      ("effort", "camera-rest-coach-muted"), ("bonus", "camera-rest-coach-muted")]
        var states: [ScreenState] = []
        for (state, frame) in frames {
            let variants = state == "active" ? ["base", "longName", "count100"] : ["base"]
            for variant in variants {
                states.append(ScreenState(
                    screen: "workout", state: state, variant: variant, sizes: standardOnly,
                    make: { fixture, _ in
                        let chrome = fixture.chrome
                        let lead = variant == "longName" ? longestExercise : nil
                        let screen = WorkoutCameraFixtures.screen(frameID: frame, chrome: chrome, lead: lead,
                                                                  reps: variant == "count100" ? 100 : 6,
                                                                  tooHardOfferIsOpen: state == "tooHard",
                                                                  questionCardIsOpen: ["effort", "bonus"].contains(state))
                        let layout = WorkoutHUDLayout.make(chrome: chrome.fitted(size: chrome.size,
                                                                                 safeInsets: chrome.safeInsets))
                        guard let card = card(state, layout: layout) else { return AnyView(screen) }
                        return AnyView(ZStack { screen; inWindow(card, chrome: chrome) })
                    },
                    required: { workoutRequired($0, state: state) }))
            }
        }
        // The skip button's card, open over a set: the only workout state whose own text follows Dynamic Type.
        states.append(ScreenState(
            screen: "workout", state: "skipCard", variant: "base", sizes: large, eases: true,
            make: { fixture, _ in
                // VoiceOver keeps it open, so no earlier cell's card times out and publishes its layout into a later
                // one.
                AnyView(WorkoutCameraFixtures.screen(frameID: "camera-active", chrome: fixture.chrome,
                                                     isVoiceOverRunning: { true }, skipCardStartsOpen: true))
            },
            required: { context in
                var required = workoutRequired(context, state: "active")
                var card = AuditRequirement(id: "camera.skipCard", role: .card)
                card.clearOf = ["camera.primary", "camera.tool.nextSet"]
                card.keepsEdgeMargin = true
                required.append(card)
                for choice in ["nextSet", "skipExercise", "changeExercise", "restartSet"] {
                    var button = AuditRequirement(id: "camera.skipCard.\(choice)", role: .control)
                    button.clearOf = ["camera.primary", "camera.tool.nextSet"]
                    button.mayCover = ["camera.tooHard"]
                    button.keepsEdgeMargin = true
                    required += [button, AuditRequirement(id: "camera.skipCard.\(choice).label", role: .text)]
                }
                return required
            }))
        return states
    }

    static func workoutRequired(_ context: AuditContext, state: String) -> [AuditRequirement] {
        var required = [AuditRequirement(id: "camera.container", role: .container)]
        guard let layout = context.layouts["camera"] as? WorkoutHUDLayout else {
            return required + [AuditRequirement(id: "camera.layout", role: .other)]
        }
        let origin = context.origin("camera.container"), size = context.size("camera.container")
        func window(_ rect: CGRect) -> CGRect { rect.offsetBy(dx: origin.x, dy: origin.y) }
        func centred(_ point: CGPoint?, _ side: CGFloat = 44) -> CGRect? {
            point.map { window(CGRect(x: $0.x - side / 2, y: $0.y - side / 2, width: side, height: side)) }
        }
        let slots = layout.slots(in: size)
        // A question card takes the side toolbar away; a split's row and a book's column stay.
        let isCard = ["effort", "bonus", "tooHard"].contains(state)
        let showsToolbar = slots == nil ? !isCard : layout.column != nil
        required += [AuditRequirement(id: "camera.title", role: .text),
                     AuditRequirement(id: "camera.repCount", role: .text),
                     AuditRequirement(id: "camera.statePill", role: .text, optional: true, composite: true),
                     AuditRequirement(id: "component.hudPill.message", role: .text, optional: true),
                     AuditRequirement(id: "camera.setLine", role: .text, optional: true, composite: true),
                     AuditRequirement(id: "camera.setLine.summary", role: .text, optional: true),
                     AuditRequirement(id: "camera.setLine.next", role: .text, optional: true),
                     AuditRequirement(id: "camera.viewPicker", role: .control, optional: true),
                     AuditRequirement(id: "camera.tooHard", role: .control, optional: true),
                     AuditRequirement(id: "camera.speaker", role: .control,
                                      planned: centred(layout.dockedControlCenter(.speaker, in: size)), centreOnly: true),
                     AuditRequirement(id: "camera.mic", role: .control,
                                      planned: centred(layout.dockedControlCenter(.microphone, in: size)),
                                      centreOnly: true),
                     AuditRequirement(id: "camera.close", role: .control,
                                      planned: centred(layout.dockedControlCenter(.close, in: size)), dock: true,
                                      centreOnly: true),
                     AuditRequirement(id: "camera.primary", role: .control,
                                      planned: slots.map { window($0.pause) }, centreOnly: true)]
        if showsToolbar {
            let centre = layout.column != nil ? layout.toolbarCenter(in: size, isVisible: true) : nil
            required.append(AuditRequirement(id: "camera.toolbar", role: .other, planned: centred(centre),
                                             dock: true, centreOnly: true))
        }
        // The column's buttons, or the row's along its slot (close, speaker and mic are listed above).
        for tool in ["exerciseGuide", "nextSet"]
        where showsToolbar || slots != nil {
            required.append(AuditRequirement(id: "camera.tool.\(tool)", role: .control))
        }
        func buttons(_ names: [String]) -> [AuditRequirement] {
            names.map { AuditRequirement(id: "camera.\($0)", role: .control) }
        }
        switch state {
        case "effort":
            required.append(AuditRequirement(id: "camera.effortCard", role: .card))
            required += buttons(["effortDecreaseButton", "effortIncreaseButton", "effortTooHardButton",
                                 "effortOkayButton", "effortEasyButton", "effortSkipButton"])
        case "bonus":
            required.append(AuditRequirement(id: "camera.bonusCard", role: .card))
            required += buttons(["bonusAcceptButton", "bonusDeclineButton"])
        case "tooHard":
            required.append(AuditRequirement(id: "camera.tooHardCard", role: .card))
            required += buttons(["tooHardDismissButton", "tooHardStopButton", "tooHardEasierButton"])
        default: break
        }
        return required
    }

    // MARK: Workout complete

    static func complete() -> [ScreenState] {
        var states: [ScreenState] = []
        for (state, variant) in [("withHistory", "base"), ("withHistory", "longName"), ("withoutHistory", "base")] {
            states.append(ScreenState(screen: "complete", state: state, variant: variant, sizes: large, make: { _, _ in
                var record = WorkoutCompleteFixtures.record
                if variant == "longName", let first = record.entries.first {
                    record.entries[0] = WorkoutRecordEntry(exerciseID: longestExercise.id,
                                                           name: longestExercise.displayName, outcome: nil,
                                                           sets: first.sets)
                }
                let router = AppRouter()
                // A workout the story started offers no history.
                if state == "withoutHistory" { router.openStory() }
                return AnyView(WorkoutCompleteScreen(viewModel: WorkoutCompleteViewModel(record: record, router: router),
                                                     onDone: {}))
            }, required: { completeRequired($0, offersHistory: state == "withHistory") }))
        }
        return states
    }

    static func completeRequired(_ context: AuditContext, offersHistory: Bool) -> [AuditRequirement] {
        var required = [AuditRequirement(id: "complete.container", role: .container)]
        guard let layout = context.layouts["complete"] as? WorkoutCompleteLayout else {
            return required + [AuditRequirement(id: "complete.layout", role: .other)]
        }
        // The layout is made from the view's frame in the window, so its rectangles are relative to that frame.
        let origin = context.origin("complete.container")
        func planned(_ rect: CGRect) -> CGRect? {
            layout.isSplit ? rect.offsetBy(dx: origin.x, dy: origin.y) : nil
        }
        let metrics = WorkoutCompletionStats(record: WorkoutCompleteFixtures.record).metrics
        for metric in metrics {
            required += ["value", "title"].map { AuditRequirement(id: "complete.stat.\(metric.id).\($0)", role: .text) }
        }
        required += [AuditRequirement(id: "complete.title", role: .text),
                     AuditRequirement(id: "complete.stats", role: .text, composite: true),
                     AuditRequirement(id: "complete.close", role: .control, planned: planned(layout.close)),
                     AuditRequirement(id: "complete.done", role: .control, planned: planned(layout.done))]
        for index in 0..<WorkoutCompleteFixtures.record.entries.count {
            required.append(AuditRequirement(id: "complete.exercise.\(index)", role: .text))
        }
        if offersHistory {
            required.append(AuditRequirement(id: "complete.history", role: .control, planned: planned(layout.history)))
        }
        return required
    }

    // MARK: Tab roots and the sheet

    static func roots() -> [ScreenState] {
        let routines = ["routines.create", "routines.emptyState", "routines.card.upperBody",
                        "routines.card.quickStrength", "routines.card.legsPush"]
        let cards = routines.filter { $0.hasPrefix("routines.card.") }
        let posture = ["posture.liveCTA", "posture.takePhoto", "posture.choosePhoto", "posture.seeAll",
                       "posture.assessment.latest", "posture.assessment.side", "posture.assessment.baseline"]
        let progress = ["progress.seeAll", "progress.workout.upperBody", "progress.workout.quickStrength",
                        "progress.workout.recent2", "progress.posture"]
        let rows = ["Spoken coaching", "Voice commands", "What you can say", "Rest between sets", "Music", "Effects",
                    "Weight units", "Start by holding position", "Joint angles",
                    "Workout reminders", "Camera & framing",
                    "Tilt warnings", "Posture display", "Privacy", "About & medical notice", "Acknowledgements",
                    "Developer diagnostics"]
        let settings = ["settings.slider.settingsMusicVolume",
                        "settings.slider.settingsEffectsVolume"] + rows.map { "settings.row.\($0)" }
        let switches = ["Spoken coaching", "Voice commands", "Music", "Effects", "Start by holding position",
                        "Joint angles", "Tilt warnings"].map { rowSwitch in
            var requirement = AuditRequirement(id: "settings.row.\(rowSwitch).switch", role: .control)
            requirement.within = "settings.row.\(rowSwitch)"
            requirement.isNativeSwitch = true
            return requirement
        }
        let roots: [(String, [String], @MainActor () -> AnyView)] = [
            ("routines", routines + cards.flatMap { ["\($0).menu", "\($0).start"] },
             { AnyView(RoutinesFixtures.designTabView) }),
            ("progress", progress, { AnyView(ProgressFixtures.designTabView()) }),
            ("posture", posture, { AnyView(PostureFixtures.designTabView()) }),
            ("settings", settings, { AnyView(SettingsFixtures.tabView()) })
        ]
        return roots.map { screen, controls, make in
            ScreenState(screen: screen, state: "root", variant: "base", sizes: large, make: { _, _ in make() },
                        required: { _ in
                tabBar
                    + [AuditRequirement(id: "\(screen).title", role: .text)]
                    + (screen == "progress" ? ["Workouts", "Sets", "Reps", "Time"].map {
                        AuditRequirement(id: "progress.stats.title.\($0)", role: .text)
                    } : [])
                    + (screen == "settings" ? switches : [])
                    + controls.map { id in
                        var requirement = AuditRequirement(id: id, role: .control)
                        // A routine card is one button, with its menu and Start drawn on top of it on purpose.
                        for part in [".menu", ".start"] where id.hasSuffix(part) {
                            requirement.within = String(id.dropLast(part.count))
                        }
                        return requirement
                    }
            })
        }
    }

    static func sheet() -> [ScreenState] {
        [ScreenState(screen: "sheet", state: "adaptiveInvitation", variant: "base", sizes: large,
                     // iOS 27 still scales the sheet in at 0.3 s.
                     eases: true,
                     make: { _, _ in
            AnyView(Color.clear.sheet(isPresented: .constant(true)) {
                AdaptiveInvitationSheet(onAccept: {}, onNotNow: {})
            })
        }, required: { _ in
            [AuditRequirement(id: "adaptive.title", role: .text),
             AuditRequirement(id: "adaptive.body", role: .text),
             AuditRequirement(id: "adaptive.accept", role: .control),
             AuditRequirement(id: "adaptive.notNow", role: .control)]
        })]
    }
}
