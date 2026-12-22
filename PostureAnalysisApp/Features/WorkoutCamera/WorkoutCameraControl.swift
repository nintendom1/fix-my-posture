import Foundation

/// Camera-screen controls mapped to the existing intent boundary.
enum WorkoutCameraControl: Equatable {
    case primary
    case exerciseGuide
    case restartSet
    case nextSet
    case skipExercise
    case changeExercise
    case coachMute
    case microphone
    case voiceCommands
    case endWorkout

    /// What the skip button's card offers now, nearest the button first.
    static func skipCardChoices(canAdvanceSet: Bool, isFollowingPlan: Bool, exerciseCount: Int,
                                isSetInProgress: Bool) -> [WorkoutCameraControl] {
        var choices: [WorkoutCameraControl] = []
        if canAdvanceSet { choices.append(.nextSet) }
        if isFollowingPlan { choices.append(.skipExercise) }
        if exerciseCount > 1 { choices.append(.changeExercise) }
        if isSetInProgress { choices.append(.restartSet) }
        return choices
    }

    static func intent(for control: WorkoutCameraControl,
                       presentation: WorkoutHUDPresentation) -> WorkoutIntent? {
        switch control {
        case .primary: return presentation.primaryAction
        case .exerciseGuide: return .showGuide
        case .restartSet: return .restartSet
        case .nextSet: return .nextSet
        case .skipExercise: return .nextExercise
        case .changeExercise: return .changeExercise
        case .coachMute: return .toggleCoachMute
        case .microphone: return .microphoneTapped
        case .voiceCommands: return .showVoiceHelp
        case .endWorkout: return .endWorkout
        }
    }
}
