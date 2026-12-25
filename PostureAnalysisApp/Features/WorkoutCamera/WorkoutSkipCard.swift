import SwiftUI

/// Where VoiceOver's focus goes around the skip button's card.
enum WorkoutSkipCardFocus: Hashable {
    case button
    case choice(WorkoutCameraControl)
}

/// Where the card of choices goes, in the screen's space.
struct WorkoutSkipCardPlacement: Equatable {
    /// The choices stay inside this, and scroll where they are taller.
    var room: CGRect
    /// True where they end at the room's right edge, so they open leftward; else they start at its left.
    var opensLeft: Bool
    /// Where the card would end: just under the button beside it, or above a laptop's row.
    var bottom: CGFloat
    /// The card's edge that faces the button, where its pointer is.
    var pointer: Edge
}

extension WorkoutHUDLayout {
    /// The room the card has: toward the picture, 20 pt from the window's edges, above Pause and below the top bar
    /// where they would meet, short of an active fold and clear of the hardware.
    func skipCardPlacement(button: CGRect, pause: CGRect?, title: CGRect?,
                           in size: CGSize) -> WorkoutSkipCardPlacement {
        let margin = Self.skipCardMargin, gap = Self.dockButtonGap
        var minX = margin - insets.leading
        var maxX = size.width + insets.trailing - margin
        // Never above the safe area's top, where an ordinary iPhone has its status bar.
        var minY = max(0, margin - insets.top)
        var maxY = size.height + insets.bottom - max(margin, insets.bottom)
        // A book's picture is to the left of its strip, and a column by the fold must not open across it.
        let opensLeft = kind == .book || button.midX > windowSize(for: size).width / 2 - insets.leading
        // The nearest row is level with the button, which puts the pointer on the button's centre.
        var bottom = button.midY + WorkoutSkipCardOutline.pointerInset

        if kind == .split {
            // Above the row, and beside Pause, which stands over the row's end.
            bottom = button.minY - gap
            maxY = bottom
            minY = max(minY, flatTop)
            if let pause { maxX = min(maxX, pause.minX - gap) }
        } else {
            if opensLeft {
                maxX = min(maxX, button.minX - gap)
            } else {
                minX = max(minX, button.maxX + gap)
            }
            if let gutter, button.minX >= gutter.maxX { minX = max(minX, gutter.maxX) }
            if let pause, pause.maxX > minX, pause.minX < maxX { maxY = min(maxY, pause.minY - gap) }
        }

        // The exercise's name and the buttons beside it keep their places; a card too tall for the rest scrolls.
        if let title, title.maxX > minX, title.minX < maxX, title.maxY <= button.minY {
            minY = max(minY, title.maxY + gap)
        }

        var room = CGRect(x: minX, y: minY, width: max(0, maxX - minX), height: max(0, maxY - minY))
        for occlusion in hardware {
            let keepOut = occlusion.offsetBy(dx: -insets.leading, dy: -insets.top)
                .insetBy(dx: -WindowChrome.clearance, dy: -WindowChrome.clearance)
            room = Self.largest(of: room, clearOf: keepOut)
        }
        let pointer: Edge = kind == .split ? .bottom : opensLeft ? .trailing : .leading
        return WorkoutSkipCardPlacement(room: room, opensLeft: opensLeft, bottom: min(bottom, room.maxY),
                                        pointer: pointer)
    }

    /// The largest part of `room` beside `keepOut`: below, above, left or right of it.
    private static func largest(of room: CGRect, clearOf keepOut: CGRect) -> CGRect {
        guard room.intersects(keepOut) else { return room }
        let parts = [
            CGRect(x: room.minX, y: keepOut.maxY, width: room.width, height: room.maxY - keepOut.maxY),
            CGRect(x: room.minX, y: room.minY, width: room.width, height: keepOut.minY - room.minY),
            CGRect(x: room.minX, y: room.minY, width: keepOut.minX - room.minX, height: room.height),
            CGRect(x: keepOut.maxX, y: room.minY, width: room.maxX - keepOut.maxX, height: room.height)
        ]
        // `size` keeps a negative side negative, where `width` and `height` would not.
        func area(_ rect: CGRect) -> CGFloat { max(0, rect.size.width) * max(0, rect.size.height) }
        return parts.max { area($0) < area($1) } ?? room
    }

    static let skipCardMargin: CGFloat = 20
}

/// The skip button's frame, Pause's and the title's, which the card is placed by.
struct WorkoutSkipCardAnchors: SwiftUI.PreferenceKey {
    enum Part: Hashable { case button, pause, title }

    static var defaultValue: [Part: Anchor<CGRect>] = [:]

    static func reduce(value: inout [Part: Anchor<CGRect>], nextValue: () -> [Part: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// True while the skip card is open, so the screen can stand above a card that shares its half.
struct WorkoutSkipCardIsOpen: SwiftUI.PreferenceKey {
    static var defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

/// The skip button: a tap opens the ways on beside it, and a second tap closes them.
struct NextSetButton: View {
    /// False where nothing applies, and then the button is off.
    let isEnabled: Bool
    let isExpanded: Bool
    let focus: AccessibilityFocusState<WorkoutSkipCardFocus?>.Binding
    let onToggle: () -> Void
    let onEscape: () -> Void

    var body: some View {
        HUDIconButton(icon: "skip_next", label: "Next set and more", isSelected: isExpanded, isEnabled: isEnabled,
                      accessibilityIdentifier: "workoutToolbar.next_set", action: onToggle)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .accessibilityAction(.escape, onEscape)
            .accessibilityFocused(focus, equals: .button)
            .anchorPreference(key: WorkoutSkipCardAnchors.self, value: .bounds) { [.button: $0] }
            .designAnchor("camera.tool.nextSet", role: .control)
            // Its own container: when the guide beside it comes back from hidden, SwiftUI otherwise gives this button the
            // frame of both, and VoiceOver's outline covers the two.
            .accessibilityElement(children: .contain)
    }
}

/// The card's outline with its pointer, as one shape.
struct WorkoutSkipCardOutline: Shape {
    static let cornerRadius: CGFloat = 18
    static let pointerHalfBase: CGFloat = 8
    /// With the gap to the button, this puts the card's edge at a strip's edge, so only the pointer reaches into it.
    static let pointerLength: CGFloat = 10
    /// How near a corner the middle of the pointer's base may come, so it never sits on the rounded part.
    static let pointerInset = cornerRadius + pointerHalfBase

    let pointer: Edge
    /// The skip button's centre, in the space of the rectangle the card is drawn in.
    let target: CGPoint

    func path(in rect: CGRect) -> Path {
        let corners = Self.pointerCorners(in: rect, pointer: pointer, target: target)
        var triangle = Path()
        triangle.addLines([corners.start, corners.tip, corners.end])
        triangle.closeSubpath()
        return RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
            .path(in: Self.body(of: rect, pointer: pointer))
            .union(triangle)
    }

    /// The card without its pointer.
    static func body(of rect: CGRect, pointer: Edge) -> CGRect {
        var body = rect
        switch pointer {
        case .leading: body.origin.x += pointerLength; body.size.width -= pointerLength
        case .trailing: body.size.width -= pointerLength
        case .top: body.origin.y += pointerLength; body.size.height -= pointerLength
        case .bottom: body.size.height -= pointerLength
        }
        return body
    }

    /// The pointer follows the button along its edge, short of the corners. Where the button is further still, its tip
    /// leans to aim at it, as far as 45 degrees.
    static func pointerCorners(in rect: CGRect, pointer: Edge,
                               target: CGPoint) -> (start: CGPoint, tip: CGPoint, end: CGPoint) {
        let body = body(of: rect, pointer: pointer)
        let isAcross = pointer == .top || pointer == .bottom
        let low = (isAcross ? body.minX : body.minY) + pointerInset
        let high = (isAcross ? body.maxX : body.maxY) - pointerInset
        let wanted = isAcross ? target.x : target.y
        let middle = min(max(wanted, low), max(low, high))
        let edge: CGFloat
        switch pointer {
        case .leading: edge = body.minX
        case .trailing: edge = body.maxX
        case .top: edge = body.minY
        case .bottom: edge = body.maxY
        }
        // How far the button's centre is out from the edge, which sets how much the tip must lean to aim there.
        let out = max(pointerLength, abs((isAcross ? target.y : target.x) - edge))
        let lean = (wanted - middle) * pointerLength / out
        let tip = middle + min(max(lean, -pointerLength), pointerLength)
        // A point into the card, so the two outlines join.
        let base: CGFloat, end: CGFloat
        switch pointer {
        case .leading: (base, end) = (body.minX + 1, rect.minX)
        case .trailing: (base, end) = (body.maxX - 1, rect.maxX)
        case .top: (base, end) = (body.minY + 1, rect.minY)
        case .bottom: (base, end) = (body.maxY - 1, rect.maxY)
        }
        func point(_ along: CGFloat, _ across: CGFloat) -> CGPoint {
            isAcross ? CGPoint(x: along, y: across) : CGPoint(x: across, y: along)
        }
        return (point(middle - pointerHalfBase, base), point(tip, end), point(middle + pointerHalfBase, base))
    }
}

/// The rows of the card, one under another, as wide as the longest needs and no wider than the room.
private struct WorkoutSkipCardRows: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = width(for: proposal, subviews)
        let height = subviews.reduce(0) { $0 + $1.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in subviews {
            let proposed = ProposedViewSize(width: bounds.width, height: nil)
            row.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: proposed)
            y += row.sizeThatFits(proposed).height
        }
    }

    private func width(for proposal: ProposedViewSize, _ subviews: Subviews) -> CGFloat {
        let longest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        return min(longest, proposal.width ?? .infinity)
    }
}

/// An icon beside its words, or above them where the longest word would break beside it (an SE at the largest text).
/// Its subviews are the icon, the words, and the longest word, hidden, to be measured.
private struct WorkoutSkipCardRowLayout: Layout {
    private let spacing: CGFloat = 10
    private let stackedSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let parts = measure(width: proposal.width, subviews)
        if parts.isStacked {
            return CGSize(width: max(parts.icon.width, parts.words.width),
                          height: parts.icon.height + stackedSpacing + parts.words.height)
        }
        return CGSize(width: parts.icon.width + spacing + parts.words.width,
                      height: max(parts.icon.height, parts.words.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let parts = measure(width: bounds.width, subviews)
        let icon = ProposedViewSize(parts.icon), words = ProposedViewSize(parts.words)
        if parts.isStacked {
            subviews[0].place(at: bounds.origin, proposal: icon)
            subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + parts.icon.height + stackedSpacing),
                              proposal: words)
        } else {
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: icon)
            subviews[1].place(at: CGPoint(x: bounds.minX + parts.icon.width + spacing, y: bounds.midY),
                              anchor: .leading, proposal: words)
        }
        subviews[2].place(at: bounds.origin, proposal: .unspecified)
    }

    private func measure(width: CGFloat?, _ subviews: Subviews) -> (icon: CGSize, words: CGSize, isStacked: Bool) {
        let icon = subviews[0].sizeThatFits(.unspecified)
        let beside = width.map { $0 - icon.width - spacing }
        // Half a point of slack: a row offered exactly its ideal width must not stack over rounding.
        let isStacked = beside.map { subviews[2].sizeThatFits(.unspecified).width > $0 + 0.5 } ?? false
        let words = subviews[1].sizeThatFits(ProposedViewSize(width: isStacked ? width : beside, height: nil))
        return (icon, words, isStacked)
    }
}

/// The open choices: one card of rows, the first nearest the skip button, with a pointer at it.
/// `WorkoutSkipCardDismissLayer` under it takes the taps elsewhere.
struct WorkoutSkipCard: View {
    let choices: [WorkoutCameraControl]
    let button: CGRect
    let placement: WorkoutSkipCardPlacement
    /// The reading direction of the rows. Everything around them is placed by the screen's own left and right.
    let contentDirection: LayoutDirection
    let focus: AccessibilityFocusState<WorkoutSkipCardFocus?>.Binding
    let onChoose: (WorkoutCameraControl) -> Void
    let onClose: () -> Void

    private static let space = "workoutSkipCard"

    var body: some View {
        Slot(placement: placement) { card }
            .coordinateSpace(name: Self.space)
            .onAppear {
                // After the choices are in the tree, or there is nothing to focus yet.
                if let first = choices.first {
                    DispatchQueue.main.async { focus.wrappedValue = .choice(first) }
                }
            }
    }

    private var card: some View {
        ViewThatFits(in: .vertical) {
            rows
            ScrollView { rows.designAuditScrollContent("camera.skipCard") }
                .defaultScrollAnchor(.bottom)
                .scrollBounceBehavior(.basedOnSize)
                .designAuditScrollViewport("camera.skipCard")
        }
        .padding(.vertical, 4)
        .padding(Edge.Set(placement.pointer), WorkoutSkipCardOutline.pointerLength)
        .background {
            GeometryReader { proxy in
                let frame = proxy.frame(in: .named(Self.space))
                let local = CGRect(origin: .zero, size: frame.size)
                let target = CGPoint(x: button.midX - frame.minX, y: button.midY - frame.minY)
                let tip = WorkoutSkipCardOutline.pointerCorners(in: local, pointer: placement.pointer,
                                                                target: target).tip
                let body = WorkoutSkipCardOutline.body(of: local, pointer: placement.pointer)
                Color.clear
                    .cameraCard(in: WorkoutSkipCardOutline(pointer: placement.pointer, target: target))
                    // For the audit: the card without its pointer, and where the pointer's tip is.
                    .overlay {
                        Color.clear
                            .frame(width: body.width, height: body.height)
                            .designAnchor("camera.skipCard", role: .card)
                            .position(x: body.midX, y: body.midY)
                        Color.clear
                            .frame(width: 1, height: 1)
                            .designAnchor("camera.skipCard.pointer", role: .other)
                            .position(tip)
                    }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, onClose)
    }

    private var rows: some View {
        WorkoutSkipCardRows {
            // Last first, so the first choice is the lowest row, nearest the button.
            ForEach(choices.reversed(), id: \.self) { choice in
                if choice != choices.last {
                    Rectangle()
                        .fill(CameraGlass.ink.opacity(0.14))
                        .frame(height: 1)
                        .padding(.horizontal, 14)
                        .accessibilityHidden(true)
                }
                row(choice, rank: choices.firstIndex(of: choice) ?? 0)
            }
        }
        .environment(\.layoutDirection, contentDirection)
    }

    private func row(_ choice: WorkoutCameraControl, rank: Int) -> some View {
        let text = Text(Self.title(choice)).font(.system(.headline, design: .rounded, weight: .heavy))
        return TapButton(cue: nil, action: { onChoose(choice) }) {
            WorkoutSkipCardRowLayout {
                Image(systemName: Self.symbol(choice))
                    // Its size is fixed, so the largest text keeps the width for its words.
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .frame(width: 24)
                    .accessibilityHidden(true)
                text
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .designAnchor("camera.skipCard.\(choice).label", role: .text, reference: text, singleLine: false)
                Text(Self.longestWord(Self.title(choice)))
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .fixedSize()
                    .hidden()
            }
            .foregroundStyle(CameraGlass.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.tap(.control))
        .accessibilityIdentifier("workoutSkipCard.\(choice)")
        .accessibilitySortPriority(Double(choices.count - rank))
        .accessibilityFocused(focus, equals: .choice(choice))
        .designAnchor("camera.skipCard.\(choice)", role: .control)
    }

    private static func longestWord(_ title: String) -> String {
        title.components(separatedBy: " ").max { $0.count < $1.count } ?? title
    }

    static func title(_ choice: WorkoutCameraControl) -> String {
        switch choice {
        case .nextSet: return "Next set"
        case .skipExercise: return "Skip to Next Exercise"
        case .changeExercise: return "Switch exercise"
        case .restartSet, .primary, .exerciseGuide, .coachMute, .microphone, .voiceCommands, .endWorkout:
            return "Restart set"
        }
    }

    private static func symbol(_ choice: WorkoutCameraControl) -> String {
        switch choice {
        case .nextSet: return "forward.end.fill"
        case .skipExercise: return "forward.fill"
        case .changeExercise: return "arrow.left.arrow.right"
        case .restartSet, .primary, .exerciseGuide, .coachMute, .microphone, .voiceCommands, .endWorkout:
            return "arrow.counterclockwise"
        }
    }

    /// Puts the card against the button's side of the room, ending under the button where it fits above that and lower
    /// down where it needs the height.
    private struct Slot: Layout {
        let placement: WorkoutSkipCardPlacement

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            proposal.replacingUnspecifiedDimensions()
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            guard let card = subviews.first else { return }
            let room = placement.room
            let ideal = card.sizeThatFits(ProposedViewSize(width: room.width, height: nil))
            let height = min(ideal.height, room.height)
            let bottom = max(placement.bottom, room.minY + height)
            let proposed = ProposedViewSize(width: room.width, height: height)
            let width = card.sizeThatFits(proposed).width
            let x = placement.opensLeft ? room.maxX - width : room.minX
            card.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + bottom - height), anchor: .topLeading,
                      proposal: proposed)
        }
    }
}

/// Under the open card, over everything else: a tap anywhere but on the skip button closes the card and does nothing
/// more.
struct WorkoutSkipCardDismissLayer: View {
    let button: CGRect
    /// The whole window in the screen's space.
    let window: CGRect
    let onClose: () -> Void

    var body: some View {
        Color.clear
            .contentShape(Outside(hole: button.offsetBy(dx: -window.minX, dy: -window.minY)), eoFill: true)
            .onTapGesture(perform: onClose)
            .accessibilityHidden(true)
            .placed(in: window)
    }

    /// Everywhere but the button, which keeps its own tap.
    struct Outside: Shape {
        let hole: CGRect

        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.addRect(rect)
            path.addEllipse(in: hole)
            return path
        }
    }
}

extension View {
    /// The other workout buttons stand back while the skip button's card is open, so none of them reads as its row.
    func fadedBySkipCard(_ isOpen: Bool) -> some View {
        opacity(isOpen ? 0.35 : 1)
            .accessibilityHidden(isOpen)
            .animation(.easeInOut(duration: 0.18), value: isOpen)
    }
}
