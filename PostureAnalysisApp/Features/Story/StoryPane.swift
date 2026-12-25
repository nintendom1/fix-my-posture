import SwiftUI

/// Places the player's parts at the rectangles `StoryLayout` plans, in the container's own coordinates. Only the
/// chooser's height comes from its content; the layout caps it and grows the sheet to hold it.
struct StoryPane: Layout {
    enum Part { case sheet, text, choices, control(StoryControl) }
    struct PartKey: LayoutValueKey { static let defaultValue = Part.sheet }

    let layout: StoryLayout
    let isAtMenu: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { layout.container }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var choices = layout.choices(height: 0)
        for subview in subviews {
            guard case .choices = subview[PartKey.self] else { continue }
            let whole = layout.choices(height: subview.sizeThatFits(.init(width: choices.width, height: nil)).height)
            // At the cap the content may settle for less, so that its list is cut part way through a row.
            choices = layout.choices(height: subview.sizeThatFits(.init(whole.size)).height)
        }
        let sheet = isAtMenu ? layout.panel(choicesHeight: choices.height) : layout.panel
        for subview in subviews {
            let rect: CGRect
            switch subview[PartKey.self] {
            case .sheet: rect = sheet
            case .text: rect = layout.text
            case .choices: rect = choices
            case .control(let control): rect = layout.place(control, over: sheet, atMenu: isAtMenu)
            }
            subview.place(at: CGPoint(x: bounds.minX + rect.minX, y: bounds.minY + rect.minY),
                          proposal: ProposedViewSize(rect.size))
        }
    }
}

/// The part of the chooser the growing sheet has reached: its top is cut by what the sheet has yet to grow, so it never
/// shows over the picture. On a laptop it grows down from the buttons and its bottom is cut.
private struct SheetReveal: Shape {
    var progress: CGFloat
    /// The height the sheet's box grows from.
    let start: CGFloat
    let down: Bool

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let hidden = (1 - progress) * max(0, rect.height - start)
        // Out to the sheet's edges, so the box keeps its shadow.
        return Path(CGRect(x: rect.minX - StoryLayout.margin, y: rect.minY - StoryStagingMath.floorTopPadding + (down ? 0 : hidden),
                           width: rect.width + 2 * StoryLayout.margin,
                           height: rect.height - hidden + StoryStagingMath.floorTopPadding + StoryLayout.margin))
    }
}

private struct SheetRevealModifier: ViewModifier {
    let progress: CGFloat
    let start: CGFloat
    let down: Bool

    func body(content: Content) -> some View {
        content.clipShape(SheetReveal(progress: progress, start: start, down: down))
    }
}

extension AnyTransition {
    /// Fades in at the pace the sheet grows from a box of this height.
    static func growing(from start: CGFloat, down: Bool) -> AnyTransition {
        .modifier(active: SheetRevealModifier(progress: 0, start: start, down: down),
                  identity: SheetRevealModifier(progress: 1, start: start, down: down)).combined(with: .opacity)
    }
}

/// Keeps her out of the picture beside the sheet: a close-up is wider than the sheet under her, and the edge where her
/// art is cut would show in the dock strip. Nothing is cut above the sheet's top, or where she stands beside it.
struct BesideSheetClip: Shape {
    var top: CGFloat
    let span: ClosedRange<CGFloat>?

    var animatableData: CGFloat {
        get { top }
        set { top = newValue }
    }

    func path(in rect: CGRect) -> Path {
        // Past the picture's own edges, so only the strip is ever cut.
        let all = rect.insetBy(dx: -rect.width, dy: -rect.height)
        guard let span else { return Path(all) }
        var path = Path(CGRect(x: all.minX, y: all.minY, width: all.width, height: max(0, top - all.minY)))
        path.addRect(CGRect(x: span.lowerBound, y: top, width: span.upperBound - span.lowerBound,
                            height: max(0, all.maxY - top)))
        return path
    }
}
