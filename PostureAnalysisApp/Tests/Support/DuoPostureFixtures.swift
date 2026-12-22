import SwiftUI
@testable import PostureAnalysisApp

/// One window the audit draws in: a Duo posture from `DuoPostures`, every field filled in from its entry, or an
/// ordinary iPhone with no regions.
struct PostureFixture: Hashable {
    let name: String
    let chrome: WindowChrome
    /// False for the three ordinary iPhones, whose findings go to the frozen phone baseline.
    let isDuo: Bool

    static func == (lhs: PostureFixture, rhs: PostureFixture) -> Bool { lhs.name == rhs.name }
    func hash(into hasher: inout Hasher) { hasher.combine(name) }

    /// Postures held in the hand, where the primary controls stay on the strip's side (rule R9).
    var isHandheld: Bool {
        ["closed", "flat", "book", "splitFlat", "splitBook", "tentLeft", "splitLeft", "splitLeftBook"].contains(name)
    }
}

enum DuoPostureFixtures {
    /// Every measured posture, as the system would describe them if it reported nothing.
    static let duo: [PostureFixture] = DuoPostures.all.map {
        PostureFixture(name: $0.name, chrome: $0.chrome, isDuo: true)
    }

    /// Ordinary iPhones: no strip, no regions, so nothing is added.
    static let controls: [PostureFixture] = [
        phone("se", CGSize(width: 375, height: 667), EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0)),
        phone("pro", CGSize(width: 393, height: 852), EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)),
        phone("proMax", CGSize(width: 440, height: 956), EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0))
    ]

    static let all = duo + controls

    static func named(_ name: String) -> PostureFixture? { all.first { $0.name == name } }

    private static func phone(_ name: String, _ size: CGSize, _ insets: EdgeInsets) -> PostureFixture {
        PostureFixture(name: name, chrome: WindowChrome(size: size, safeInsets: insets, divisions: [], occlusions: [],
                                                        source: .none), isDuo: false)
    }
}
