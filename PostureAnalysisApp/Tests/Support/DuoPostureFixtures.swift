import SwiftUI
@testable import PostureAnalysisApp

/// One window the audit draws in: a Duo posture from `DuoPostures`, every field filled in from its entry, or an
/// ordinary iPhone with no regions.
struct PostureFixture: Hashable {
    let name: String
    let chrome: WindowChrome
    /// False for the three ordinary iPhones, whose findings go to the frozen phone baseline.
    let isDuo: Bool
    /// Held in the hand, where the primary controls stay on the strip's side (rule R9).
    let isHandheld: Bool

    static func == (lhs: PostureFixture, rhs: PostureFixture) -> Bool { lhs.name == rhs.name }
    func hash(into hasher: inout Hasher) { hasher.combine(name) }
}

enum DuoPostureFixtures {
    /// Whether each posture is held in the hand. Every entry of the table needs its answer here.
    private static let handheld = [
        "closed": true, "tentRight": false, "tentLeft": true, "flat": true, "book": true, "splitFlat": true,
        "splitBook": true, "laptop": false, "tall": false, "splitLeft": true, "splitLeftBook": true
    ]

    /// Every measured posture, as the system would describe them if it reported nothing.
    static let duo: [PostureFixture] = DuoPostures.all.map {
        guard let isHandheld = handheld[$0.name] else { fatalError("Say whether \($0.name) is handheld") }
        return PostureFixture(name: $0.name, chrome: $0.chrome, isDuo: true, isHandheld: isHandheld)
    }

    /// The inner screen's fold band, lying across it in a laptop and down it in a book.
    static let fold = DuoPostures.laptop.division!.frame
    static let gutter = DuoPostures.book.division!.frame

    /// Ordinary iPhones: no strip, no regions, so nothing is added.
    static let controls: [PostureFixture] = [
        phone("se", CGSize(width: 375, height: 667), EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0)),
        phone("pro", CGSize(width: 393, height: 852), EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)),
        phone("proMax", CGSize(width: 440, height: 956), EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0))
    ]

    static let all = duo + controls

    /// The short run's windows, one for each thing that differs: the smallest with the strip on the right, the shortest
    /// with it on the left, a fold down the middle, a fold across, and the smallest ordinary iPhone.
    static let sample = ["closed", "tentLeft", "book", "laptop", "se"]

    /// All of `fixtures`, or in the short run those of them named.
    static func tiered(_ fixtures: [PostureFixture] = all, short: [String] = sample,
                       in test: String = #function) -> [PostureFixture] {
        TestTier.cases(fixtures, short: fixtures.filter { short.contains($0.name) }, in: test)
    }

    static func named(_ name: String) -> PostureFixture? { all.first { $0.name == name } }

    /// A window the table has no posture for, or one that differs from its posture: nothing reported but `clock`, and
    /// the shape resolved from the size unless given.
    static func chrome(_ size: CGSize, _ insets: EdgeInsets = EdgeInsets(), shape: WindowShape? = nil,
                       clock: CGRect? = nil) -> WindowChrome {
        let reported = clock.map { [WindowChrome.Occlusion(kind: .clock, region: .init(frame: $0), isFallback: false)] }
        return WindowChrome.resolved(size: size, safeInsets: insets, divisions: [], occlusions: reported ?? [],
                                     shape: shape)
    }

    private static func phone(_ name: String, _ size: CGSize, _ insets: EdgeInsets) -> PostureFixture {
        PostureFixture(name: name, chrome: WindowChrome(size: size, safeInsets: insets, divisions: [], occlusions: [],
                                                        source: .none), isDuo: false, isHandheld: false)
    }
}
