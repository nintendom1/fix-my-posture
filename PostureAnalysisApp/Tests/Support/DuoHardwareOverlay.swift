import SwiftUI
@testable import PostureAnalysisApp

/// The hardware drawn over an audit picture, so a reviewer sees what the screen hides: the dock strip grey, the clock
/// block orange, the cutout black with a red edge (dashed when filled in from `DuoPostures`), an active fold hatched
/// red and an inactive one dashed, the safe area dashed cyan, and each keep-out dotted 8 pt out. No anchors.
struct DuoHardwareOverlay: View {
    let chrome: WindowChrome

    var body: some View {
        Canvas { context, size in
            if let strip = chrome.strip {
                context.fill(Path(strip.rect), with: .color(.gray.opacity(0.35)))
            }
            let content = chrome.content
            context.stroke(Path(content), with: .color(.cyan), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            for division in chrome.divisions {
                let path = Path(division.frame)
                if division.isActive {
                    context.fill(path, with: .color(.red.opacity(0.25)))
                    var hatch = Path()
                    var x = division.frame.minX - division.frame.height
                    while x < division.frame.maxX {
                        hatch.move(to: CGPoint(x: x, y: division.frame.maxY))
                        hatch.addLine(to: CGPoint(x: x + division.frame.height, y: division.frame.minY))
                        x += 10
                    }
                    var clipped = context
                    clipped.clip(to: path)
                    clipped.stroke(hatch, with: .color(.red), lineWidth: 1)
                } else {
                    context.stroke(path, with: .color(.red), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
            }
            for occlusion in chrome.occlusions {
                let frame = occlusion.frame
                let dash: [CGFloat] = occlusion.isFallback ? [4, 3] : []
                switch occlusion.kind {
                case .clock:
                    context.fill(Path(frame), with: .color(.orange.opacity(0.35)))
                    context.stroke(Path(frame), with: .color(.orange), style: StrokeStyle(lineWidth: 2, dash: dash))
                case .cutout:
                    let capsule = Path(roundedRect: frame, cornerRadius: min(frame.width, frame.height) / 2)
                    context.fill(capsule, with: .color(.black))
                    context.stroke(capsule, with: .color(.red), style: StrokeStyle(lineWidth: 2, dash: dash))
                case .other:
                    context.stroke(Path(frame), with: .color(.purple), style: StrokeStyle(lineWidth: 2, dash: dash))
                }
                context.stroke(Path(chrome.keepOut(occlusion)), with: .color(.yellow),
                               style: StrokeStyle(lineWidth: 1, dash: [1, 3]))
            }
            _ = size
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// `image` with the overlay drawn on it, at the image's scale.
    @MainActor
    static func compose(_ image: UIImage, chrome: WindowChrome) -> UIImage {
        let renderer = ImageRenderer(content: ZStack(alignment: .topLeading) {
            Image(uiImage: image).resizable().frame(width: chrome.size.width, height: chrome.size.height)
            DuoHardwareOverlay(chrome: chrome).frame(width: chrome.size.width, height: chrome.size.height)
        })
        renderer.scale = image.scale
        return renderer.uiImage ?? image
    }
}
