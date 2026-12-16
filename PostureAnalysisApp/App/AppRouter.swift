import Foundation
import Observation

/// Something the story overlay was opened for, other than the next visit.
enum StoryRequest: Equatable {
    /// A scene by name, for developers. Changes no story state.
    case developer(String)
    /// A scene already seen, from Progress.
    case replay(String)
    /// A past week's rating, from Progress.
    case rating(Int)
}

/// Navigation state shared by the four tab stacks. This type has no SwiftUI dependency.
@MainActor
@Observable
final class AppRouter {
    var selectedTab: AppTab
    private(set) var paths: [AppTab: [AppRoute]]
    private(set) var presentedFullScreenRoute: AppRoute? {
        // Leaving Settings, by dismissal or by another full-screen route replacing it, ends its calibration.
        didSet { if presentedFullScreenRoute != .settings { isCalibratingInSettings = false } }
    }
    /// True while Settings owns a pushed calibration, so reminder taps leave that flow in place.
    var isCalibratingInSettings = false
    /// True while the Continue Story overlay is up. It sits above the tab view, not in a stack or a cover, so Home
    /// can dissolve underneath it.
    private(set) var isStoryOpen = false
    /// When the overlay opened. `StoryTransitionTimeline` is a pure function of the time since then.
    private(set) var storyOpenedAt: Date?
    /// What the overlay was asked to show. Nil plays whatever the story plan says.
    private(set) var storyRequest: StoryRequest?

    /// The scene a developer asked for by name (the DEBUG bridge).
    var storyScene: String? {
        if case .developer(let scene) = storyRequest { return scene }
        return nil
    }

    init(selectedTab: AppTab = .train) {
        self.selectedTab = selectedTab
        paths = Dictionary(uniqueKeysWithValues: AppTab.allCases.map { ($0, []) })
    }

    func path(for tab: AppTab) -> [AppRoute] {
        paths[tab, default: []]
    }

    func setPath(_ path: [AppRoute], for tab: AppTab) {
        paths[tab] = path
    }

    /// Selecting the current tab again returns that stack to its root.
    func select(_ tab: AppTab) {
        guard selectedTab == tab else {
            selectedTab = tab
            return
        }
        paths[tab] = []
    }

    /// Pushes into the route's owning stack, or presents settings and the workout camera full screen.
    func open(_ route: AppRoute) {
        closeStory()
        selectedTab = route.owningTab
        if route.isPresentedFullScreen {
            presentedFullScreenRoute = route
        } else {
            paths[route.owningTab, default: []].append(route)
        }
    }

    /// Presents a full-screen route (settings or the workout camera) over the current tab without switching tabs.
    func present(_ route: AppRoute) {
        guard route.isPresentedFullScreen else { return open(route) }
        closeStory()
        presentedFullScreenRoute = route
    }

    /// Opens the Continue Story overlay from Home. Direct Training never goes through it, and a full-screen route
    /// (a workout, Settings) keeps the screen, so the overlay does not open over one.
    func openStory(at date: Date = Date(), scene: String? = nil) {
        openStory(at: date, request: scene.map(StoryRequest.developer))
    }

    func openStory(at date: Date = Date(), request: StoryRequest?) {
        guard presentedFullScreenRoute == nil, !isStoryOpen else { return }
        isStoryOpen = true
        storyOpenedAt = date
        storyRequest = request
    }

    /// Presents a workout from inside the story: the overlay stays underneath and the scene carries on when the
    /// workout closes.
    func presentOverStory(_ route: AppRoute) {
        guard route.isPresentedFullScreen else { return }
        presentedFullScreenRoute = route
    }

    func closeStory() {
        guard isStoryOpen else { return }
        isStoryOpen = false
        storyOpenedAt = nil
        storyRequest = nil
    }

    /// Returns to the Train tab's root: closes any full-screen route and clears the Train stack. Other tabs keep theirs.
    func showTrainRoot() {
        closeStory()
        presentedFullScreenRoute = nil
        paths[.train] = []
        selectedTab = .train
    }

    func dismissFullScreen() {
        presentedFullScreenRoute = nil
    }
}
