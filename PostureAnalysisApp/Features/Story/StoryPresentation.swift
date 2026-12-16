import Foundation

/// The presentation numbers in `Resources/Story/presentation.json`, which the story editor's preview reads too.
struct StoryPresentation: Decodable {
    struct Sprite: Decodable {
        struct Anchor: Decodable { let x, y: CGFloat }

        let faceAnchor: Anchor
        let heightShare, horizontalTravelShare, cutOverlap, zoomToFaceMinimumScale: CGFloat
        let presenceSeconds: Double
        let presenceSlide, hiddenExtra: CGFloat
    }

    struct Dialogue: Decodable {
        let baseHeight, maximumShare, floorTopPadding, floorBottomMinimum, floorBottomExtra: CGFloat
    }

    struct Stage: Decodable {
        let minimumSeconds, dissolveMinimumSeconds, zoomToFaceMinimumSeconds: Double
        /// The app takes this from `TimelineMath.reducedFadeDuration`; a test keeps the two equal.
        let reducedFadeSeconds: Double
    }

    struct Backdrop: Decodable { let fullyBlurredAt: Double }

    struct Text: Decodable {
        struct Speeds: Decodable { let slow, normal, fast: Double }

        let charactersPerSecond: Speeds
    }

    /// The app takes this from `MusicTiming.crossfade`; a test keeps the two equal.
    struct Music: Decodable { let crossfadeSeconds: Double }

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

    /// The file ships in the app, so failing to read it is a broken build.
    static let shared: StoryPresentation = {
        do { return try load(bundle: .main) } catch { fatalError("Story/presentation.json: \(error)") }
    }()
}
