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

    /// Where the clock and battery block stands against a side edge (`WindowChrome.dockClock`). Nil on every ordinary
    /// iPhone. Derived from `\.windowChrome`; layouts read the chrome itself.
    var dockClock: CGRect? {
        get { self[DockClockKey.self] }
        set { self[DockClockKey.self] = newValue }
    }
}

private struct WindowShapeReader: ViewModifier {
    @State private var chrome = WindowChrome.unknown

    func body(content: Content) -> some View {
        content
            .windowChrome(chrome)
            // In a background, so the content keeps its identity and its layout; ordinary iPhones only ever see `.phone`.
            .background {
                GeometryReader { proxy in
                    Color.clear
                        .background(HingeWatcher())
                        .onChange(of: Self.chrome(of: proxy), initial: true) { _, new in chrome = new }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
    }

    /// The window's chrome: what the system reports on iOS 27.1, each category it leaves out filled in from
    /// `DuoPostures`. Reported geometry is never replaced.
    private static func chrome(of proxy: GeometryProxy) -> WindowChrome {
        var divisions: [WindowChrome.Division] = []
        var occlusions: [WindowChrome.Occlusion] = []
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            divisions = proxy.reservedRegions(kind: .division, options: .includeInactive).map {
                WindowChrome.Division(region: .init(frame: $0.frame, margins: $0.margins), isActive: $0.isActive,
                                      isFallback: false)
            }
            occlusions = WindowChrome.classify(
                proxy.reservedRegions(kind: .occlusion).map { WindowChrome.Region(frame: $0.frame, margins: $0.margins) },
                size: proxy.size)
        }
        #endif
        return WindowChrome.resolved(size: proxy.size, safeInsets: proxy.safeAreaInsets, divisions: divisions,
                                     occlusions: occlusions)
    }
}

extension View {
    /// Sets `\.windowChrome`, and `\.windowShape`, `\.isHalfFolded` and `\.dockClock` from it, for everything below.
    /// Apply it once, at the top of the app.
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
