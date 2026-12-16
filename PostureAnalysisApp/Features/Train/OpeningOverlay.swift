import SwiftUI

// The opening and the Continue Story transition are pure functions of the time since they began
// (`OpeningTimeline.frame(at:)`, `StoryTransitionTimeline.frame(at:)`), drawn with `TimelineView(.animation)`.
// No code may read the music position to drive an animation, or the reverse (owner decision 2026-12-14, see
// THIRD_PARTY_NOTICES.md): the music is CC BY-ND, so nothing here is synchronized to it.

private struct OpeningModelKey: EnvironmentKey {
    static let defaultValue: OpeningModel? = nil
}

extension EnvironmentValues {
    /// The shell's opening. nil in previews and tests, where Home is simply settled.
    var openingModel: OpeningModel? {
        get { self[OpeningModelKey.self] }
        set { self[OpeningModelKey.self] = newValue }
    }
}

extension OpeningModel {
    /// The date to draw at, so the opening holds while the app is inactive and then carries on.
    func activeDate(_ date: Date) -> Date {
        guard case .playing(let start) = phase else { return date }
        return AppActivity.shared.activeDate(date, since: start)
    }
}

extension View {
    /// Slides one of Home's seven opening layers in (heading, hero, training, cycle, Quick Start title, exercises,
    /// tab bar) and leaves the view untouched once the opening has settled.
    func openingLayer(_ index: Int) -> some View {
        modifier(OpeningLayerModifier(index: index))
    }
}

enum OpeningLayerWrapping {
    /// Whether a Home layer is wrapped in the opening's moving `TimelineView`. Only while the opening plays; settled,
    /// skipped or never played, the live controls are returned bare.
    @MainActor
    static func wraps(_ model: OpeningModel?) -> Bool { model?.isActive ?? false }
}

private struct OpeningLayerModifier: ViewModifier {
    let index: Int
    @Environment(\.openingModel) private var model
    @Environment(\.motionPolicy) private var motionPolicy

    @ViewBuilder
    func body(content: Content) -> some View {
        // Only while the opening plays is the layer wrapped. Once it settles (or was never played) the content is
        // returned bare: no TimelineView, opacity, offset or blur. A layer left wrapped kept the hit area it had
        // mid-slide, so Settings (and the other controls) did not answer a touch until something scrolled.
        if OpeningLayerWrapping.wraps(model), let model {
            TimelineView(.animation(minimumInterval: nil, paused: !AppActivity.shared.isActive)) { context in
                let layer = model.layer(index, at: model.activeDate(context.date), reduced: motionPolicy == .reduced)
                content
                    .opacity(layer.opacity)
                    .offset(x: layer.xOffset)
                    .blur(radius: layer.blur)
            }
        } else {
            content
        }
    }
}

extension View {
    /// Offsets the view only when there is something to offset by (a design-snapshot aid), so ordinary Home carries
    /// no offset modifier at all.
    @ViewBuilder
    func offsetIfNeeded(y: CGFloat?) -> some View {
        if let y, y != 0 { offset(y: y) } else { self }
    }
}

/// The opening, drawn over the real Home. A tap skips it. At Reduce Motion it is a 0.2 s fade of the layers only.
struct OpeningOverlay: View {
    let model: OpeningModel

    @Environment(\.motionPolicy) private var motionPolicy

    var body: some View {
        let reduced = motionPolicy == .reduced
        TimelineView(.animation(minimumInterval: nil, paused: !AppActivity.shared.isActive)) { context in
            let frame = model.frame(at: model.activeDate(context.date), reduced: reduced)
            OpeningFrameView(frame: frame)
                .onChange(of: frame.isSettled) { _, settled in
                    if settled { model.finish() }
                }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .allowsHitTesting(!reduced)
        .onTapGesture { model.skip() }
        .onAppear { model.begin(now: Date()) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeAccessibility.skipOpening)
        .accessibilityHint("Double tap to skip")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("home.opening")
    }
}

/// One frame of the opening: veil, title, tab bar cover, and the reflection, glass and flare. Pure in `frame`.
struct OpeningFrameView: View {
    let frame: OpeningTimeline.Frame

    var body: some View {
        ZStack {
            // The tab bar is UIKit, so layer 6 fades it in by lifting a cover off it.
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Rectangle()
                    .fill(Color(hex: RePhaseColors.Hex.ambientEnd))
                    .frame(height: Metrics.Size.tabBar + 8)
                    .opacity(1 - tabBarLayerOpacity)
            }
            RePhaseColors.ambientGradient
                .opacity(frame.veilOpacity)
            VStack(spacing: 6) {
                Text(Branding.installedName.uppercased())
                    .font(HomeStyle.sans(.caption, weight: .semibold))
                    .tracking(3)
                    .foregroundStyle(HomeStyle.muted)
                Text(Branding.appTitle)
                    .font(HomeStyle.serif(.largeTitle))
                    .foregroundStyle(HomeStyle.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .opacity(frame.titleOpacity)
            RePhaseSheenView(
                reflectionOpacity: frame.reflectionOpacity,
                reflectionOffsetPercent: frame.reflectionOffsetPercent,
                glassOpacity: frame.glassOpacity,
                glassOffsetPercent: frame.glassOffsetPercent,
                flareOpacity: frame.flareOpacity
            )
        }
    }

    private var tabBarLayerOpacity: Double {
        frame.layers.indices.contains(6) ? frame.layers[6].opacity : 1
    }
}
