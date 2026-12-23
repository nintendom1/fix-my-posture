import SwiftUI

/// What the window is shaped like, from its size and fold and never from the device model. `phone` is every ordinary
/// iPhone, and the default.
enum WindowShape: Equatable {
    case phone
    /// A phone-width window with little height: a foldable's outer screen, or the app in one half of its inner screen.
    case short
    /// Taller than wide and tablet-sized: a foldable's inner screen held upright, lying flat. Home and Story keep the
    /// phone arrangement; the workout gives the camera the whole screen.
    case tall
    /// Wider than tall. `gutter` is the fold when it is standing half open like a book.
    case wide(gutter: CGRect?)
    /// Wider than tall, under 500 pt high and with no usable fold: a foldable standing in a V with its outer screen
    /// sideways (tent mode), 678×466 pt.
    case shortWide
    /// Half open with the fold across the window: an upright half above it and a flat half below.
    case laptop(fold: CGRect)

    /// Below this height-to-width ratio a phone-width window is `short`. The squattest ordinary iPhone, the SE, is 1.78;
    /// the iPhone Duo's outer screen is 1.45.
    static let shortAspect: CGFloat = 1.6
    /// The Duo's outer screen is 466 pt wide and its inner screen, held upright, 669 pt, which is `tall`.
    static let phoneWidthLimit: CGFloat = 600
    /// Each side of a fold needs this much room before a layout splits there.
    static let minimumHalf: CGFloat = 200
    /// A wider-than-tall window under this height, with no fold, is `shortWide`.
    static let shortWideHeightLimit: CGFloat = 500

    /// - Parameters:
    ///   - size: the whole window, safe areas included.
    ///   - fold: the fold's rectangle in the window while the phone is partly folded; nil when it is flat or absent.
    static func resolve(size: CGSize, fold: CGRect?) -> WindowShape {
        guard size.width > 0, size.height > 0 else { return .phone }
        if let fold, fold.width >= fold.height,
           fold.minY >= minimumHalf, size.height - fold.maxY >= minimumHalf {
            return .laptop(fold: fold)
        }
        if size.width > size.height {
            guard let fold, fold.height > fold.width,
                  fold.minX >= minimumHalf, size.width - fold.maxX >= minimumHalf else {
                return size.height < shortWideHeightLimit ? .shortWide : .wide(gutter: nil)
            }
            return .wide(gutter: fold)
        }
        if size.width >= phoneWidthLimit { return .tall }
        if size.height / size.width < shortAspect { return .short }
        return .phone
    }

    /// The camera picture that suits the space this shape gives it.
    var cameraPicture: CameraPictureShape {
        switch self {
        case .phone, .short: return .standard
        case .tall, .wide(gutter: .some): return .tall
        // A tent's stage is landscape, where covering it with a 3:4 picture would cut off head and feet.
        case .wide(gutter: nil), .shortWide, .laptop: return .wide
        }
    }
}

/// The shape of the upright camera picture, as the person sees it.
enum CameraPictureShape: Equatable {
    /// The camera's own 16:9 picture, turned upright. Every ordinary iPhone, always.
    case standard
    /// 3:4, taller than wide.
    case tall
    /// 4:3, wider than tall.
    case wide
}

private struct WindowShapeKey: EnvironmentKey {
    static let defaultValue = WindowShape.phone
}

extension EnvironmentValues {
    var windowShape: WindowShape {
        get { self[WindowShapeKey.self] }
        set { self[WindowShapeKey.self] = newValue }
    }
}
