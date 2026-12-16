import Foundation

/// The presentation numbers in `Resources/Story/presentation.json`, which the story editor's preview reads too.
struct StoryPresentation: Decodable, Equatable {
    struct Sprite: Decodable, Equatable {
        struct Anchor: Decodable, Equatable { let x, y: CGFloat }

        let faceAnchor: Anchor
        let heightShare, horizontalTravelShare, cutOverlap, zoomToFaceMinimumScale: CGFloat
        let presenceSeconds: Double
        let presenceSlide, hiddenExtra: CGFloat
    }

    struct Dialogue: Decodable, Equatable {
        let baseHeight, maximumShare, floorTopPadding, floorBottomMinimum, floorBottomExtra: CGFloat
    }

    struct Stage: Decodable, Equatable {
        let minimumSeconds, dissolveMinimumSeconds, zoomToFaceMinimumSeconds: Double
        /// The app takes this from `TimelineMath.reducedFadeDuration`; a test keeps the two equal.
        let reducedFadeSeconds: Double
    }

    struct Backdrop: Decodable, Equatable { let fullyBlurredAt: Double }

    struct Text: Decodable, Equatable {
        struct Speeds: Decodable, Equatable { let slow, normal, fast: Double }

        let charactersPerSecond: Speeds
    }

    /// The app takes this from `MusicTiming.crossfade`; a test keeps the two equal.
    struct Music: Decodable, Equatable { let crossfadeSeconds: Double }

    let sprite: Sprite
    let dialogue: Dialogue
    let stage: Stage
    let backdrop: Backdrop
    let text: Text
    let music: Music

    static func load(bundle: Bundle) throws -> StoryPresentation {
        let url = bundle.bundleURL.appendingPathComponent("Story/presentation.json")
        return try JSONDecoder().decode(StoryPresentation.self, from: Data(contentsOf: url))
    }

    /// The file's numbers, for when it cannot be read: screens outside the story use them too. A test keeps the
    /// two equal.
    static let builtIn = StoryPresentation(
        sprite: Sprite(
            faceAnchor: .init(x: 0.5, y: 0.43), heightShare: 0.66, horizontalTravelShare: 0.35, cutOverlap: 32,
            zoomToFaceMinimumScale: 1.6, presenceSeconds: 0.3, presenceSlide: 18, hiddenExtra: 24
        ),
        dialogue: Dialogue(baseHeight: 170, maximumShare: 0.4, floorTopPadding: 12, floorBottomMinimum: 12, floorBottomExtra: 8),
        stage: Stage(minimumSeconds: 0.05, dissolveMinimumSeconds: 0.6, zoomToFaceMinimumSeconds: 0.8, reducedFadeSeconds: 0.2),
        backdrop: Backdrop(fullyBlurredAt: 12),
        text: Text(charactersPerSecond: .init(slow: 24, normal: 45, fast: 90)),
        music: Music(crossfadeSeconds: 0.5)
    )

    static let shared: StoryPresentation = {
        do { return try load(bundle: .main) } catch {
            assertionFailure("Story/presentation.json: \(error)")
            return builtIn
        }
    }()
}
