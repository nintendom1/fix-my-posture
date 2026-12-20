import SwiftUI

/// Where a sheet's card goes when the window has a side strip (a foldable's dock with the clock and battery). Pure, so
/// the rule is tested with literal numbers.
struct DockSheetLayout: Equatable {
    /// Padding that keeps the card off the strip; zero on both sides for an ordinary iPhone.
    let leadingPadding: CGFloat
    let trailingPadding: CGFloat

    init(leadingInset: CGFloat, trailingInset: CGFloat) {
        leadingPadding = max(0, leadingInset)
        trailingPadding = max(0, trailingInset)
    }

    /// True when a strip exists on either side.
    var isDocked: Bool { leadingPadding > 0 || trailingPadding > 0 }

    /// The card's frame in a host of `size`: the whole host less the strips.
    func cardFrame(in size: CGSize) -> CGRect {
        CGRect(x: leadingPadding, y: 0,
               width: max(0, size.width - leadingPadding - trailingPadding), height: size.height)
    }
}

/// Makes a dismissible sheet stop at the window's side strip: the card is drawn here, with the strip left uncovered
/// and the app dimmed behind it. Without a strip it presents exactly as before.
private struct DockAwareSheetModifier: ViewModifier {
    /// Nil keeps the system's own background.
    let background: AnyShapeStyle?
    let cornerRadius: CGFloat?
    /// Nil leaves the system's automatic grabber.
    let showsGrabber: Bool?

    /// Measured from this modifier's outermost view, never from the padded content.
    @State private var insets = EdgeInsets()

    private static let defaultCardRadius: CGFloat = 32

    private var layout: DockSheetLayout {
        DockSheetLayout(leadingInset: insets.leading, trailingInset: insets.trailing)
    }

    func body(content: Content) -> some View {
        let layout = layout
        let radius = cornerRadius ?? Self.defaultCardRadius
        let framed = content
            .background {
                if layout.isDocked {
                    Rectangle().fill(background ?? AnyShapeStyle(Color(uiColor: .systemBackground)))
                        .ignoresSafeArea(.container, edges: .vertical)
                }
            }
            .overlay(alignment: .top) {
                if layout.isDocked, showsGrabber == true {
                    Capsule().fill(Color.secondary.opacity(0.45))
                        .frame(width: 36, height: 5)
                        .padding(.top, 6)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .clipShape(UnevenRoundedRectangle(
                topLeadingRadius: layout.isDocked ? radius : 0,
                bottomLeadingRadius: layout.leadingPadding > 0 ? radius : 0,
                bottomTrailingRadius: layout.trailingPadding > 0 ? radius : 0,
                topTrailingRadius: layout.isDocked ? radius : 0))
            .padding(.leading, layout.leadingPadding)
            .padding(.trailing, layout.trailingPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Start from the sheet's real edges: the root view is otherwise laid out inside the strip already.
            .ignoresSafeArea(.container, edges: .horizontal)
            .background {
                // A full-bleed probe reports the true insets and never sees the padded content.
                Color.clear.ignoresSafeArea()
                    .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { newValue in
                        // Only the horizontal sides matter, so a keyboard or fold elsewhere never re-lays the card.
                        let next = EdgeInsets(top: 0, leading: newValue.leading, bottom: 0, trailing: newValue.trailing)
                        if next != insets { insets = next }
                    }
            }
            .presentationDragIndicator(indicator(isDocked: layout.isDocked))
            .presentationCornerRadius(cornerRadius)
        if let background {
            framed.presentationBackground(layout.isDocked ? AnyShapeStyle(Color.clear) : background)
        } else if layout.isDocked {
            // The system's default background has no value to hand back, so only this case branches.
            framed.presentationBackground(.clear)
        } else {
            framed
        }
    }

    private func indicator(isDocked: Bool) -> Visibility {
        if isDocked { return .hidden }
        switch showsGrabber {
        case .some(true): return .visible
        case .some(false): return .hidden
        case .none: return .automatic
        }
    }
}

extension View {
    /// Apply to the root view of a dismissible `.sheet`, in place of its `presentationBackground`,
    /// `presentationCornerRadius` and `presentationDragIndicator`. Detents stay with the caller.
    func dockAwareSheet<S: ShapeStyle>(background: S, cornerRadius: CGFloat? = nil,
                                       showsGrabber: Bool? = nil) -> some View {
        modifier(DockAwareSheetModifier(background: AnyShapeStyle(background), cornerRadius: cornerRadius,
                                        showsGrabber: showsGrabber))
    }

    /// A sheet that keeps the system's own background.
    func dockAwareSheet(cornerRadius: CGFloat? = nil, showsGrabber: Bool? = nil) -> some View {
        modifier(DockAwareSheetModifier(background: nil, cornerRadius: cornerRadius, showsGrabber: showsGrabber))
    }
}
