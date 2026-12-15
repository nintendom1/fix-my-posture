import SwiftUI
import UIKit

/// Locates and loads the bundled Re:Phase art, at `Art/...` in the app bundle root.
/// Missing files return nil rather than crashing.
enum RePhaseArt {
    enum SpriteArt: String, CaseIterable, Sendable {
        case full
        case chibi
    }

    enum Backdrop: String, CaseIterable, Sendable {
        case gym = "gym"
        case gymBlur = "gym-blur"
    }

    /// The eleven face overlays shipped for both sprite sets, in manifest order.
    static let expressions = [
        "smile", "smile2", "normal", "laugh", "delighted", "sad",
        "angry", "annoyed", "smug", "sleepy", "shocked"
    ]

    private final class BundleToken {}

    /// The app bundle, also when running inside a test host.
    static var defaultBundle: Bundle { Bundle(for: BundleToken.self) }

    /// The app bundle holds the art at its root under `Art/`. `Resources/Art` is a legacy fallback.
    private static let roots = ["Art", "Resources/Art"]

    static func spriteBaseURL(_ art: SpriteArt, bundle: Bundle? = nil) -> URL? {
        url(subdirectory: "Sprites/\(art.rawValue)", name: "base", ext: "png", bundle: bundle)
    }

    static func spriteFaceURL(_ art: SpriteArt, expression: String, bundle: Bundle? = nil) -> URL? {
        url(subdirectory: "Sprites/\(art.rawValue)", name: "face-\(expression)", ext: "png", bundle: bundle)
    }

    static func backdropURL(_ backdrop: Backdrop, bundle: Bundle? = nil) -> URL? {
        url(subdirectory: "Backdrops", name: backdrop.rawValue, ext: "jpg", bundle: bundle)
    }

    private static func url(subdirectory: String, name: String, ext: String, bundle: Bundle?) -> URL? {
        let bundle = bundle ?? defaultBundle
        for root in roots {
            if let url = bundle.url(forResource: name, withExtension: ext, subdirectory: "\(root)/\(subdirectory)") {
                return url
            }
        }
        return nil
    }

    private static let cache = NSCache<NSURL, UIImage>()

    /// Loads (and caches) an image, or nil if the file is missing or unreadable.
    static func image(at url: URL?) -> UIImage? {
        guard let url else { return nil }
        if let cached = cache.object(forKey: url as NSURL) { return cached }
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(image, forKey: url as NSURL)
        return image
    }
}
