import Foundation

/// The semantic tone used by today's HUD. SwiftUI owns the mapping to its existing colors.
enum WorkoutHUDStatusTone: Equatable {
    case endPosition
    case tracked
    case attention
    case subdued
}

enum WorkoutHUDPrimaryButtonKind: Equatable {
    case start
    case startSet
    case pause
    case resume
    case disabled
}

struct WorkoutHUDPrimaryButton: Equatable {
    let kind: WorkoutHUDPrimaryButtonKind
    let label: String

    var systemImageName: String {
        switch kind {
        case .pause: return "pause.fill"
        case .start, .startSet, .resume, .disabled: return "play.fill"
        }
    }

    var isEnabled: Bool { kind != .disabled }

    var command: WorkoutCommand? {
        switch kind {
        case .start, .startSet: return .start
        case .pause: return .pause
        case .resume: return .resume
        case .disabled: return nil
        }
    }
}

enum WorkoutHUDRestTone: Equatable {
    case waiting
    case ready
}

/// The minimal exercise data needed to preserve existing HUD wording.
struct WorkoutHUDExercise: Equatable {
    let id: ExerciseID
    let displayName: String
    let targetLabel: String
    let startsByHolding: Bool
    let startPositionInstruction: String
    let sets: Int
    let setsAndRepsLabel: String
    let equipment: ExerciseEquipment
    let countsArmsIndependently: Bool
    let perSide: Bool
    let sideLimb: ExerciseSideLimb
    let targetReps: ClosedRange<Int>
    let restSeconds: Int
    let tracking: ExerciseTracking
    let doseUnit: ExerciseDoseUnit
    let hasViewChoice: Bool
    let viewPreference: ExerciseViewPreference

    init(id: ExerciseID, displayName: String, targetLabel: String, startsByHolding: Bool,
         startPositionInstruction: String, sets: Int, setsAndRepsLabel: String,
         equipment: ExerciseEquipment, countsArmsIndependently: Bool,
         perSide: Bool = false, sideLimb: ExerciseSideLimb = .arm,
         targetReps: ClosedRange<Int> = 1...1, restSeconds: Int = 60,
         tracking: ExerciseTracking = .camera, doseUnit: ExerciseDoseUnit = .reps,
         hasViewChoice: Bool = false, viewPreference: ExerciseViewPreference = .auto) {
        self.id = id
        self.displayName = displayName
        self.targetLabel = targetLabel
        self.startsByHolding = startsByHolding
        self.startPositionInstruction = startPositionInstruction
        self.sets = sets
        self.setsAndRepsLabel = setsAndRepsLabel
        self.equipment = equipment
        self.countsArmsIndependently = countsArmsIndependently
        self.perSide = perSide
        self.sideLimb = sideLimb
        self.targetReps = targetReps
        self.restSeconds = restSeconds
        self.tracking = tracking
        self.doseUnit = doseUnit
        self.hasViewChoice = hasViewChoice
        self.viewPreference = viewPreference
    }

    init(exercise: ExerciseDefinition, startsByHolding: Bool? = nil, restSeconds: Int? = nil,
         viewPreference: ExerciseViewPreference = .auto) {
        self.init(id: exercise.id,
                  displayName: exercise.displayName,
                  targetLabel: exercise.targetLabel,
                  startsByHolding: startsByHolding ?? exercise.startsByHolding,
                  startPositionInstruction: exercise.guide.startPositionInstruction,
                  sets: exercise.sets,
                  setsAndRepsLabel: exercise.setsAndRepsLabel,
                  equipment: exercise.equipment,
                  countsArmsIndependently: exercise.countsArmsIndependently,
                  perSide: exercise.perSide,
                  sideLimb: exercise.sideLimb,
                  targetReps: exercise.targetReps,
                  restSeconds: restSeconds ?? exercise.restSeconds,
                  tracking: exercise.tracking,
                  doseUnit: exercise.doseUnit,
                  hasViewChoice: exercise.hasViewChoice,
                  viewPreference: viewPreference)
    }

    var isSelfReported: Bool { tracking == .selfReported }

    /// "10 reps" or "20 s".
    var targetAmountLabel: String {
        doseUnit == .seconds ? "\(targetLabel) s" : "\(targetLabel) reps"
    }

    func sideLabel(_ side: BodySide) -> String {
        "\(side == .left ? "Left" : "Right") \(sideLimb.rawValue)"
    }

    var perSideTargetSuffix: String {
        perSide && sideLimb == .leg ? " each leg" : ""
    }
}

struct WorkoutHUDInputs: Equatable {
    let visual: WorkoutVisualInputs
    let exercise: WorkoutHUDExercise?
    let voiceCommandsAvailable: Bool
    let currentSetNumber: Int
    let currentSide: BodySide?
    let repCount: Int
    let repEventCount: Int
    let isRestingBeforeNextExercise: Bool
    let planPositionLabel: String?
    let planName: String?
    let nextPlanExercise: WorkoutHUDExercise?
    let cameraViewTag: String?
    /// Seconds left in a timed hold that is running or paused.
    let holdRemaining: TimeInterval?
    /// The tilt cue's text; tent mode words it differently.
    var tiltInstruction = PhoneTiltPolicy.message

    init(visual: WorkoutVisualInputs, exercise: WorkoutHUDExercise?, voiceCommandsAvailable: Bool,
         currentSetNumber: Int, currentSide: BodySide?, repCount: Int, repEventCount: Int,
         isRestingBeforeNextExercise: Bool, planPositionLabel: String?,
         planName: String? = nil, nextPlanExercise: WorkoutHUDExercise? = nil, holdRemaining: TimeInterval? = nil,
         cameraViewTag: String? = nil) {
        self.visual = visual
        self.exercise = exercise
        self.voiceCommandsAvailable = voiceCommandsAvailable
        self.currentSetNumber = currentSetNumber
        self.currentSide = currentSide
        self.repCount = repCount
        self.repEventCount = repEventCount
        self.isRestingBeforeNextExercise = isRestingBeforeNextExercise
        self.planPositionLabel = planPositionLabel
        self.planName = planName
        self.nextPlanExercise = nextPlanExercise
        self.holdRemaining = holdRemaining
        self.cameraViewTag = cameraViewTag
    }

    init(session: WorkoutSession, visual: WorkoutVisualInputs, voiceCommandsAvailable: Bool) {
        self.init(
            visual: visual,
            exercise: session.exercise.map {
                WorkoutHUDExercise(
                    exercise: $0,
                    startsByHolding: session.effectiveStartsByHolding,
                    restSeconds: session.restDurationSeconds ?? session.effectiveRestSeconds ?? $0.restSeconds,
                    viewPreference: session.viewPreference(for: $0.id)
                )
            },
            voiceCommandsAvailable: voiceCommandsAvailable,
            currentSetNumber: session.currentSetNumber,
            currentSide: session.currentSide,
            repCount: session.repCount,
            repEventCount: session.repEventCount,
            isRestingBeforeNextExercise: session.isRestingBeforeNextExercise,
            planPositionLabel: session.planPositionLabel,
            planName: session.isFollowingPlan ? session.plan?.name : nil,
            nextPlanExercise: Self.nextPlanExercise(in: session),
            holdRemaining: session.holdRemaining(at: visual.now),
            cameraViewTag: session.cameraViewTag
        )
    }

    private static func nextPlanExercise(in session: WorkoutSession) -> WorkoutHUDExercise? {
        guard session.isFollowingPlan, let plan = session.plan else { return nil }
        for item in plan.items.dropFirst(session.planIndex + 1) {
            guard let definition = session.exercises.first(where: { $0.id == item.exerciseID }) else { continue }
            return WorkoutHUDExercise(exercise: item.resolved(from: definition)
                .withTarget(sets: item.sets, reps: item.targetReps))
        }
        return nil
    }
}

struct WorkoutHUDPresentation: Equatable {
    let statusText: String
    let statusTone: WorkoutHUDStatusTone
    let primaryButton: WorkoutHUDPrimaryButton
    let setLabel: String?
    let restLabel: String?
    let restTone: WorkoutHUDRestTone?
    /// The exercise plan line shown under the set label (for example, "Exercise 2 of 5").
    let planProgressLabel: String?
    /// The live line shown by Voice Commands help.
    let progressLine: String?
    let showsRepProgress: Bool
    let repEventCount: Int
    let isSetInProgress: Bool
    let canAdvanceSet: Bool
    let canEndWorkout: Bool
    let pillLabel: String
    let pillIcon: String
    let instructionText: String?
    let subtitle: String?
    let restCountdownText: String?
    let primaryAction: WorkoutIntent?
    let primaryActionLabel: String?
    let primaryActionIcon: String?
    let setSummary: String?
    let nextLine: String?
    let counterText: String
    let counterTargetText: String?
    let progressValue: Double
}

/// Pure display rules for the camera HUD and Voice Commands progress header.
enum WorkoutHUDPresenter {
    static let hintAlternation: TimeInterval = 4

    static func derive(_ inputs: WorkoutHUDInputs) -> WorkoutHUDPresentation {
        let phase = inputs.visual.phase
        let exercise = inputs.exercise

        let statusText: String
        let statusTone: WorkoutHUDStatusTone
        switch phase {
        case .choosingExercise, .changingExercise:
            statusText = "Choose an exercise"
            statusTone = .subdued
        case .framing:
            statusText = inputs.visual.framing.guidance?.shortText ?? "Hold still"
            statusTone = .attention
        case .ready:
            if let exercise, !exercise.startsByHolding {
                statusText = inputs.voiceCommandsAvailable ? "Say \u{201C}start\u{201D} or tap play" : "Tap play to start"
            } else if inputs.voiceCommandsAvailable, Int(inputs.visual.now / hintAlternation) % 2 == 1 {
                statusText = "Say \u{201C}what can I say\u{201D} for commands"
            } else if let exercise {
                statusText = "\(exercise.startPositionInstruction) to begin"
            } else {
                statusText = "Ready"
            }
            statusTone = .endPosition
        case .exercising where exercise?.isSelfReported == true:
            statusText = exercise?.doseUnit == .seconds ? "Holding" : "Your set"
            statusTone = .tracked
        case .exercising:
            statusText = inputs.visual.isCounting
                ? "Counting"
                : (inputs.visual.framing.guidance?.shortText ?? FramingGuidance.stepIntoView.shortText)
            statusTone = inputs.visual.isCounting ? .tracked : .attention
        case .paused:
            statusText = "Paused"
            statusTone = .subdued
        case .resting:
            statusText = "Resting"
            statusTone = .subdued
        case .exerciseComplete:
            statusText = "Exercise complete"
            statusTone = .subdued
        case .ended:
            statusText = "Workout ended"
            statusTone = .subdued
        }

        let primaryButton: WorkoutHUDPrimaryButton
        switch phase {
        case .exercising:
            primaryButton = WorkoutHUDPrimaryButton(kind: .pause, label: "Pause")
        case .paused:
            primaryButton = WorkoutHUDPrimaryButton(kind: .resume, label: "Resume")
        case .resting:
            primaryButton = WorkoutHUDPrimaryButton(kind: .startSet, label: "Start set \(inputs.currentSetNumber)")
        case .framing, .ready:
            primaryButton = WorkoutHUDPrimaryButton(kind: .start, label: "Start")
        case .choosingExercise, .changingExercise, .exerciseComplete, .ended:
            primaryButton = WorkoutHUDPrimaryButton(kind: .disabled, label: "Start")
        }

        let sideLabel = inputs.currentSide.map { side in
            guard let exercise, exercise.perSide else { return "" }
            return " · \(exercise.sideLabel(side))"
        } ?? ""
        let setLabel: String?
        if let exercise {
            switch phase {
            case .resting:
                setLabel = "Next: set \(inputs.currentSetNumber) of \(exercise.sets)\(sideLabel)"
            case .exerciseComplete:
                setLabel = "All \(exercise.sets) sets done"
            default:
                setLabel = "Set \(inputs.currentSetNumber) of \(exercise.sets)\(sideLabel)"
            }
        } else {
            setLabel = nil
        }

        let restLabel = inputs.visual.restRemaining.map { "Rest \(format($0))" }
        let restTone: WorkoutHUDRestTone? = inputs.visual.restRemaining.map { $0 > 0 ? .waiting : .ready }

        let planProgressLabel: String?
        if inputs.isRestingBeforeNextExercise, let exercise {
            planProgressLabel = "Up next: \(exercise.displayName) · \(exercise.setsAndRepsLabel)"
        } else {
            planProgressLabel = inputs.planPositionLabel
        }

        let progressLine: String?
        if let exercise {
            switch phase {
            case .exercising where exercise.doseUnit == .seconds, .paused where exercise.doseUnit == .seconds:
                progressLine = "Set \(inputs.currentSetNumber) of \(exercise.sets) · \(format(inputs.holdRemaining ?? 0)) left"
            case .exercising where exercise.isSelfReported, .paused where exercise.isSelfReported:
                progressLine = "Set \(inputs.currentSetNumber) of \(exercise.sets) · \(exercise.targetAmountLabel)"
            case .exercising, .paused:
                progressLine = "Set \(inputs.currentSetNumber) of \(exercise.sets) · \(inputs.repCount) reps"
            case .resting:
                progressLine = inputs.visual.restRemaining.map { "Resting · \(format($0))" }
            default:
                progressLine = nil
            }
        } else {
            progressLine = nil
        }

        let semanticState = WorkoutVisualState.derive(inputs.visual)
        let cameraCopy = cameraCopy(for: semanticState, inputs: inputs)
        let restCountdownText = semanticState.primary == .rest
            ? inputs.visual.restRemaining.map(format)
            : nil
        // A self-reported set ends when the user says so: the main button is Done instead of Pause.
        let isSelfReportedSet = phase == .exercising && exercise?.isSelfReported == true
        let primaryAction = isSelfReportedSet ? .nextSet : primaryAction(for: semanticState.primary)
        let primaryActionLabel = isSelfReportedSet ? "Done" : primaryLabel(for: semanticState.primary)
        let primaryActionIcon = isSelfReportedSet ? "check" : primaryIcon(for: semanticState.primary)

        let setSummary = exercise.map { value in
            let side = inputs.currentSide.map { " · \(value.sideLabel($0))" } ?? ""
            let target = value.doseUnit == .seconds ? "\(value.targetLabel) s" : value.targetLabel
            return "Set \(inputs.currentSetNumber) of \(value.sets) · target \(target)\(value.perSideTargetSuffix)\(side)"
        }
        let nextLine = nextLine(for: inputs, phase: phase)
        let subtitle: String?
        let baseSubtitle: String?
        if let planName = inputs.planName, let position = inputs.planPositionLabel {
            baseSubtitle = "\(planName) · \(position.replacingOccurrences(of: "Exercise", with: "exercise"))"
        } else {
            baseSubtitle = setSummary
        }
        // The camera-view tag is appended, so the plan position or set summary stays visible.
        let subtitleParts = [baseSubtitle, inputs.cameraViewTag].compactMap { $0 }
        subtitle = subtitleParts.isEmpty ? nil : subtitleParts.joined(separator: " · ")
        let progressValue: Double
        if let exercise, exercise.doseUnit == .seconds, let remaining = inputs.holdRemaining {
            progressValue = min(max(1 - remaining / Double(max(1, exercise.targetReps.upperBound)), 0), 1)
        } else if semanticState.primary == .rest, let exercise, let remaining = inputs.visual.restRemaining {
            progressValue = min(max(1 - remaining / Double(max(1, exercise.restSeconds)), 0), 1)
        } else if let exercise {
            progressValue = min(max(Double(inputs.repCount) / Double(max(1, exercise.targetReps.upperBound)), 0), 1)
        } else {
            progressValue = 0
        }

        return WorkoutHUDPresentation(statusText: statusText,
                                      statusTone: statusTone,
                                      primaryButton: primaryButton,
                                      setLabel: setLabel,
                                      restLabel: restLabel,
                                      restTone: restTone,
                                      planProgressLabel: planProgressLabel,
                                      progressLine: progressLine,
                                      showsRepProgress: exercise != nil,
                                      repEventCount: inputs.repEventCount,
                                      isSetInProgress: isSetInProgress(phase),
                                      canAdvanceSet: canAdvanceSet(phase),
                                      canEndWorkout: phase != .ended,
                                      pillLabel: pillLabel(semanticState, exercise: exercise),
                                      pillIcon: semanticState.iconName,
                                      instructionText: cameraCopy,
                                      subtitle: subtitle,
                                      restCountdownText: restCountdownText,
                                      primaryAction: primaryAction,
                                      primaryActionLabel: primaryActionLabel,
                                      primaryActionIcon: primaryActionIcon,
                                      setSummary: setSummary,
                                      nextLine: nextLine,
                                      counterText: counterText(inputs, restCountdownText: restCountdownText),
                                      counterTargetText: counterTargetText(inputs, restCountdownText: restCountdownText),
                                      progressValue: progressValue)
    }

    /// The big number: rest countdown, then a hold's time left (or its length before it starts), then the
    /// self-reported target, then the camera's count.
    private static func counterText(_ inputs: WorkoutHUDInputs, restCountdownText: String?) -> String {
        if let restCountdownText { return restCountdownText }
        guard let exercise = inputs.exercise else { return "\(inputs.repCount)" }
        if exercise.doseUnit == .seconds {
            return format(inputs.holdRemaining ?? TimeInterval(exercise.targetReps.upperBound))
        }
        return exercise.isSelfReported ? "\(exercise.targetReps.upperBound)" : "\(inputs.repCount)"
    }

    private static func counterTargetText(_ inputs: WorkoutHUDInputs, restCountdownText: String?) -> String? {
        guard restCountdownText == nil, let exercise = inputs.exercise else { return nil }
        if exercise.doseUnit == .seconds { return nil }
        if exercise.isSelfReported { return exercise.targetReps.upperBound == 1 ? "rep" : "reps" }
        return "/ \(exercise.targetReps.upperBound)"
    }

    private static func pillLabel(_ state: WorkoutVisualState, exercise: WorkoutHUDExercise?) -> String {
        guard state.primary == .active, let exercise, exercise.isSelfReported else { return state.label }
        return exercise.doseUnit == .seconds ? "Holding" : "Your set"
    }

    private static func cameraCopy(for state: WorkoutVisualState, inputs: WorkoutHUDInputs) -> String? {
        switch state.primary {
        case .ready:
            guard let exercise = inputs.exercise else { return nil }
            return exercise.startsByHolding ? exercise.startPositionInstruction : "Tap Start to begin"
        case .active:
            if let exercise = inputs.exercise, exercise.isSelfReported {
                return exercise.doseUnit == .seconds
                    ? "Hold steady. Tap Done to stop early."
                    : "Do \(exercise.targetAmountLabel), then tap Done."
            }
            return inputs.exercise?.id == .shoulderPress ? "Breathe out as you press." : nil
        case .paused:
            return "Say “resume” or tap play"
        case .tip:
            return state.activeTip?.text
        case .rest:
            return nextLine(for: inputs, phase: inputs.visual.phase) ?? "Rest up"
        case .lost:
            return "Step back so both arms are in view"
        case .tilt:
            return inputs.tiltInstruction
        case .complete:
            return nil
        }
    }

    private static func primaryAction(for state: WorkoutVisualState.Primary) -> WorkoutIntent? {
        switch state {
        case .ready: return .start
        case .active, .tip, .lost, .tilt: return .pause
        case .paused: return .resume
        case .rest: return .nextSet
        case .complete: return nil
        }
    }

    private static func primaryLabel(for state: WorkoutVisualState.Primary) -> String? {
        switch state {
        case .ready: return "Start set"
        case .active, .tip, .lost, .tilt: return "Pause"
        case .paused: return "Resume"
        case .rest: return "Skip rest"
        case .complete: return nil
        }
    }

    private static func primaryIcon(for state: WorkoutVisualState.Primary) -> String? {
        switch state {
        case .ready, .paused: return "play_arrow"
        case .active, .tip, .lost, .tilt: return "pause"
        case .rest: return "skip_next"
        case .complete: return nil
        }
    }

    private static func nextLine(for inputs: WorkoutHUDInputs, phase: WorkoutPhase) -> String? {
        guard let exercise = inputs.exercise else { return nil }
        if inputs.isRestingBeforeNextExercise {
            return "Next: set 1 of \(exercise.sets) · \(exercise.targetAmountLabel)\(exercise.perSideTargetSuffix)"
        }
        if phase == .resting {
            return "Next: set \(inputs.currentSetNumber) of \(exercise.sets) · \(exercise.targetAmountLabel)\(exercise.perSideTargetSuffix)"
        }
        if let next = inputs.nextPlanExercise {
            let displayName = next.displayName.replacingOccurrences(of: "One-Arm ", with: "")
            return "Next: \(displayName)"
        }
        guard inputs.currentSetNumber < exercise.sets else { return nil }
        return "Next: set \(inputs.currentSetNumber + 1) of \(exercise.sets) · \(exercise.targetAmountLabel)\(exercise.perSideTargetSuffix)"
    }

    static func format(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private static func isSetInProgress(_ phase: WorkoutPhase) -> Bool {
        switch phase {
        case .exercising, .paused: return true
        default: return false
        }
    }

    private static func canAdvanceSet(_ phase: WorkoutPhase) -> Bool {
        isSetInProgress(phase) || phase == .resting
    }
}
