import Foundation

extension AppRoute {
    /// The music area a route plays. No `default`, so a new route cannot compile without choosing music.
    /// Fanfares are triggered elsewhere.
    var musicArea: MusicArea {
        switch self {
        case .train, .workoutComplete:
            return .home
        case .settings:
            return .settings
        case .routines, .routine, .routineEditor, .library, .exercise:
            return .routines
        case .workout, .todaySession, .calibration:
            return .workout
        case .progress, .history:
            return .progress
        case .posture, .postureHistory, .assessment, .livePostureCheck, .photoAssessment,
             .capturePosturePhoto, .importPosturePhoto:
            return .posture
        }
    }
}
