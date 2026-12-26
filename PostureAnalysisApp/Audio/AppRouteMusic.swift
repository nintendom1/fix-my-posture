import Foundation

extension AppTab {
    /// The music of a tab's root screen. No `default`.
    var rootMusicArea: MusicArea {
        switch self {
        case .train: return .home
        case .routines: return .routines
        case .progress: return .progress
        case .posture: return .posture
        case .settings: return .settings
        }
    }
}

extension AppRouter {
    /// The area the visible screen plays: the full-screen route, else the selected tab's top route, else its root.
    /// Sheets are not routes, so they keep the music of the screen beneath them.
    var currentMusicArea: MusicArea {
        if let route = presentedFullScreenRoute { return route.musicArea }
        // The Continue Story overlay plays the story track; closing it returns to the screen's own area.
        if isStoryOpen { return .story }
        if let route = path(for: selectedTab).last { return route.musicArea }
        return selectedTab.rootMusicArea
    }
}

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
