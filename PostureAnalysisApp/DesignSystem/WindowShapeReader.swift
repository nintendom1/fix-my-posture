import SwiftUI

private struct IsHalfFoldedKey: EnvironmentKey {
    static let defaultValue = false
}

private struct DockClockKey: EnvironmentKey {
    static let defaultValue: CGRect? = nil
}

extension EnvironmentValues {
    /// True while the phone is partly folded: the system reports an active fold across the window.
    var isHalfFolded: Bool {
        get { self[IsHalfFoldedKey.self] }
        set { self[IsHalfFoldedKey.self] = newValue }
    }

    /// Where the system's clock and battery block stands in the window, from the occlusion regions the system reports on
    /// iOS 27.1. Nil on every ordinary iPhone and when the system reports none; layouts then use measured numbers.
    var dockClock: CGRect? {
        get { self[DockClockKey.self] }
        set { self[DockClockKey.self] = newValue }
    }
}

/// What the window looks like right now: its size with safe areas, and the active fold, if any.
struct WindowShapeSnapshot: Equatable {
    var size: CGSize
    var fold: CGRect?
    /// The clock and battery block in the dock strip, when the system reports it.
    var clock: CGRect?

    var shape: WindowShape { WindowShape.resolve(size: size, fold: fold) }
}

private struct WindowShapeReader: ViewModifier {
    @State private var snapshot = WindowShapeSnapshot(size: .zero, fold: nil)

    func body(content: Content) -> some View {
        content
            .environment(\.windowShape, snapshot.shape)
            .environment(\.isHalfFolded, snapshot.fold != nil)
            .environment(\.dockClock, snapshot.clock)
            // In a background, so the content keeps its identity and its layout; ordinary iPhones only ever see `.phone`.
            .background {
                GeometryReader { proxy in
                    Color.clear
                        .background(HingeWatcher())
                        .onChange(of: Self.snapshot(of: proxy), initial: true) { _, new in snapshot = new }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
    }

    private static func snapshot(of proxy: GeometryProxy) -> WindowShapeSnapshot {
        var fold: CGRect?
        var clock: CGRect?
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            // Only an active division counts: a closed or flat phone has none.
            fold = proxy.reservedRegions(kind: .division).first { $0.isActive }?.frame
            clock = dockClock(in: proxy.reservedRegions(kind: .occlusion).map(\.frame), width: proxy.size.width)
        }
        #endif
        return WindowShapeSnapshot(size: proxy.size, fold: fold, clock: clock)
    }
}

/// The clock block among the occlusion regions: the largest one that is narrow and against a side edge, where the dock
/// strip is. Pure, so a test can check it. Nil when none qualifies.
func dockClock(in frames: [CGRect], width: CGFloat) -> CGRect? {
    let narrow: CGFloat = 120
    return frames
        .filter { $0.width <= narrow && $0.width >= 40 && ($0.minX <= 0.5 || $0.maxX >= width - 0.5) }
        .max { $0.width * $0.height < $1.width * $1.height }
}

extension View {
    /// Sets `\.windowShape` and `\.isHalfFolded` for everything below. Apply it once, at the top of the app.
    func readsWindowShape() -> some View { modifier(WindowShapeReader()) }
}

/// Puts the hinge probe on this view's window once it has one.
private struct HingeWatcher: UIViewRepresentable {
    final class Carrier: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            FoldableProbe.shared.observe(self)
        }
    }

    func makeUIView(context: Context) -> Carrier { Carrier() }
    func updateUIView(_ view: Carrier, context: Context) {}
}
