import SwiftUI

/// What every `.sheet` root applies. The pane is Apple's standard full-width sheet, so it covers a foldable's side strip
/// (the dock with the clock and battery), and its content runs across the strip with the usual margins from the real
/// window edges. A custom card that stopped at the strip was tried and still showed Apple's panel behind the strip.
/// Ordinary iPhones have no horizontal safe inset, so `ignoresSafeArea` changes nothing there.
///
/// Where the hardware would meet the content, the content steps in (`WindowChrome.sheetPadding`); the pane does not.
///
/// A nil value keeps the system default for that setting, so each site presents exactly as it did before.
private struct FullWidthSheetModifier<Background: ShapeStyle>: ViewModifier {
    let background: Background
    let cornerRadius: CGFloat?
    /// Nil leaves the system's automatic grabber.
    let showsGrabber: Bool?

    func body(content: Content) -> some View {
        content
            .modifier(SheetClearance())
            .presentationBackground(background)
            .presentationCornerRadius(cornerRadius)
            .presentationDragIndicator(FullWidthSheet.indicator(showsGrabber))
    }
}

/// The no-background variant: the system's own background stays.
private struct FullWidthSystemSheetModifier: ViewModifier {
    let cornerRadius: CGFloat?
    let showsGrabber: Bool?

    func body(content: Content) -> some View {
        content
            .modifier(SheetClearance())
            .presentationCornerRadius(cornerRadius)
            .presentationDragIndicator(FullWidthSheet.indicator(showsGrabber))
    }
}

private struct SheetClearance: ViewModifier {
    @Environment(\.windowChrome) private var chrome
    /// The sheet's content area in the window.
    @State private var frame = CGRect.zero

    func body(content: Content) -> some View {
        // Exactly the space offered, however big the content, so the added room can't move what is measured.
        let step = chrome.sheetPadding(for: frame)
        let room = content
            .environment(\.sheetStep, step)
            .padding(step)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .onGeometryChange(for: CGRect.self) { [active = chrome.hasHardware] in
                active ? $0.frame(in: .global) : .zero
            } action: { new in Task { @MainActor in frame = new } }
            .ignoresSafeArea(.container, edges: .horizontal)
        if #available(iOS 18.0, *) {
            room.presentationSizing(BesideFoldSizing(width: chrome.cardWidthBesideFold))
        } else {
            // No fallback for a book card too narrow to pick a side of the fold: no foldable runs iOS 17.
            room
        }
    }
}

/// How far a sheet's content has stepped in from the pane's edges.
private struct SheetStepKey: EnvironmentKey {
    static let defaultValue = EdgeInsets()
}

extension EnvironmentValues {
    var sheetStep: EdgeInsets {
        get { self[SheetStepKey.self] }
        set { self[SheetStepKey.self] = newValue }
    }
}

/// Lets a background reach the pane's edges on `edges` where the content has stepped in; elsewhere it changes nothing.
private struct ReachSheetEdges: ViewModifier {
    @Environment(\.sheetStep) private var step
    let edges: Edge.Set

    func body(content: Content) -> some View {
        content.padding(EdgeInsets(top: edges.contains(.top) ? -step.top : 0,
                                   leading: edges.contains(.leading) ? -step.leading : 0,
                                   bottom: edges.contains(.bottom) ? -step.bottom : 0,
                                   trailing: edges.contains(.trailing) ? -step.trailing : 0))
    }
}

/// The system's own size, or a card wide enough to hold the content on one side of a half-open fold.
@available(iOS 18.0, *)
private struct BesideFoldSizing: PresentationSizing {
    let width: CGFloat?

    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        var size = AutomaticPresentationSizing.automatic.proposedSize(for: root, context: context)
        if let width { size.width = width }
        return size
    }
}

enum FullWidthSheet {
    static func indicator(_ showsGrabber: Bool?) -> Visibility {
        switch showsGrabber {
        case .some(true): return .visible
        case .some(false): return .hidden
        case .none: return .automatic
        }
    }
}

extension View {
    /// For a background drawn inside a `fullWidthSheet`.
    func reachesSheetEdges(_ edges: Edge.Set = .all) -> some View { modifier(ReachSheetEdges(edges: edges)) }

    /// Apply to the root view of a `.sheet`, in place of its `presentationBackground`, `presentationCornerRadius` and
    /// `presentationDragIndicator`. Detents stay with the caller.
    func fullWidthSheet<S: ShapeStyle>(background: S, cornerRadius: CGFloat? = nil,
                                       showsGrabber: Bool? = nil) -> some View {
        modifier(FullWidthSheetModifier(background: background, cornerRadius: cornerRadius, showsGrabber: showsGrabber))
    }

    /// A sheet that keeps the system's own background.
    func fullWidthSheet(cornerRadius: CGFloat? = nil, showsGrabber: Bool? = nil) -> some View {
        modifier(FullWidthSystemSheetModifier(cornerRadius: cornerRadius, showsGrabber: showsGrabber))
    }
}
