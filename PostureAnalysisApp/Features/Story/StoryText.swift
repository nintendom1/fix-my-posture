import SwiftUI

/// A line that types out without moving: the whole line is laid out at once and the part not yet typed is drawn
/// clear, so no word ever jumps to the next row.
struct StoryTypedText: View {
    let text: String
    let revealedCount: Int

    var body: some View { Text(Self.attributed(text, revealedCount: revealedCount)) }

    static func attributed(_ text: String, revealedCount: Int) -> AttributedString {
        var typed = AttributedString(String(text.prefix(revealedCount)))
        var rest = AttributedString(String(text.dropFirst(revealedCount)))
        rest.foregroundColor = .clear
        typed.append(rest)
        return typed
    }
}

/// Text that scrolls when it is longer than its place, and then never stops cleanly between two lines: the place ends
/// part way through a line, or, where that would leave no whole line, under a short fade while there is more below.
struct PeekingText<Content: View>: View {
    struct Paragraph { let text: String; let font: Font }

    /// The scroll view's name in the audit.
    let id: String
    /// What `content` draws, one under the other, so its lines can be measured.
    let paragraphs: [Paragraph]
    var spacing: CGFloat = 0
    /// How far below its place a cut may reach, into empty padding.
    var spill: CGFloat = 0
    /// True to fill the height it is offered; else it is as tall as its text, up to that.
    var fills = false
    @ViewBuilder let content: Content

    /// The paragraphs, one part for each hard line break. A `.scene` statement is one line of its file, but the parser lets
    /// Unicode's own line separators through, and two of them make an empty row, which is no place to cut.
    private var parts: [(part: LineCut.Part, paragraph: Paragraph)] {
        paragraphs.flatMap { paragraph in
            let rows = paragraph.text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            return rows.enumerated().map { index, row in
                let isBlank = row.allSatisfy(\.isWhitespace)
                return (LineCut.Part(isBlank: isBlank, spacing: index == rows.count - 1 ? spacing : nil),
                        Paragraph(text: isBlank ? " " : String(row), font: paragraph.font))
            }
        }
    }

    var body: some View {
        let parts = parts
        LineCut(parts: parts.map(\.part), spill: spill, fills: fills) {
            ScrollView {
                content
                    .designAuditScrollContent(id)
                    .anchorPreference(key: PeekKey.self, value: .bounds) { Peek(content: $0) }
            }
            .scrollBounceBehavior(.basedOnSize)
            .designAuditScrollViewport(id)
            Color.clear.anchorPreference(key: PeekKey.self, value: .bounds) { Peek(fade: $0) }
            // The same text again, only to measure: a whole part, then one line and two of its font.
            ForEach(Array(parts.enumerated()), id: \.offset) { _, item in
                Text(item.paragraph.text).font(item.paragraph.font).hidden()
                Text("A").font(item.paragraph.font).hidden()
                Text("A\nA").font(item.paragraph.font).hidden()
            }
        }
        .overlayPreferenceValue(PeekKey.self) { peek in
            GeometryReader { proxy in
                if let content = peek.content.map({ proxy[$0] }), let fade = peek.fade.map({ proxy[$0] }),
                   fade.height > 0, content.maxY > fade.maxY + 1 {
                    LinearGradient(colors: [RePhaseColors.porcelain.opacity(0), RePhaseColors.porcelain],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(width: fade.width, height: fade.height)
                        .designAnchor("\(id).fade", role: .other)
                        .offset(x: fade.minX, y: fade.minY)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Where the scrolling text and the fade over its end stand.
private struct Peek {
    var content: Anchor<CGRect>?
    var fade: Anchor<CGRect>?
}

private struct PeekKey: SwiftUI.PreferenceKey {
    static let defaultValue = Peek()
    static func reduce(value: inout Peek, nextValue: () -> Peek) {
        let next = nextValue()
        value = Peek(content: value.content ?? next.content, fade: value.fade ?? next.fade)
    }
}

/// Places a scroll view of text so that its end shows part of a line. Its subviews are the scroll view, the fade, and
/// three measures for each part (`PeekingText`).
struct LineCut: Layout {
    /// Text up to a hard line break or a paragraph's end. After a break the next part follows as the next line does.
    struct Part {
        var isBlank = false
        /// The space after a paragraph; nil at a break inside one.
        var spacing: CGFloat?
    }

    var parts: [Part]
    var spill: CGFloat = 0
    var fills = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let scroll = subviews.first else { return .zero }
        let ideal = scroll.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let room = proposal.height ?? ideal.height
        return CGSize(width: proposal.width ?? ideal.width, height: fills ? room : min(ideal.height, room))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 2 else { return }
        let end = Self.end(of: lines(subviews, width: bounds.width), room: bounds.height, spill: spill)
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: end.height))
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + end.height - end.fade),
                          proposal: ProposedViewSize(width: bounds.width, height: end.fade))
        for measure in subviews.dropFirst(2) { measure.place(at: bounds.origin, proposal: .zero) }
    }

    /// The place in the scrolling text of each line with something to read on it.
    private func lines(_ subviews: Subviews, width: CGFloat) -> [ClosedRange<CGFloat>] {
        var lines: [ClosedRange<CGFloat>] = []
        var top: CGFloat = 0
        for (index, part) in zip(stride(from: 2, to: subviews.count - 2, by: 3), parts) {
            let height = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            let one = subviews[index + 1].sizeThatFits(.unspecified).height
            let pitch = subviews[index + 2].sizeThatFits(.unspecified).height - one
            guard pitch > 0 else { continue }
            let count = max(1, Int(((height - one) / pitch).rounded()) + 1)
            if !part.isBlank {
                for row in 0..<count {
                    let start: CGFloat = top + CGFloat(row) * pitch
                    lines.append(start...(start + one))
                }
            }
            top += height + (part.spacing ?? pitch - one)
        }
        return lines
    }

    /// Where the visible part ends, and how much of its end fades.
    ///
    /// Text that fits has all its room. Longer text ends between half and two thirds of the way down a line, where the
    /// letters show but are plainly cut, using `spill` if that shows more. Where only the first line would be left to
    /// cut, it stays whole and the end fades instead: the end of that line, if only empty rows show under it.
    static func end(of lines: [ClosedRange<CGFloat>], room: CGFloat, spill: CGFloat) -> (height: CGFloat, fade: CGFloat) {
        guard let first = lines.first, let last = lines.last, last.upperBound > room + 0.5 else { return (room, 0) }
        func depth(_ line: ClosedRange<CGFloat>, _ share: CGFloat) -> CGFloat {
            line.lowerBound + share * (line.upperBound - line.lowerBound)
        }
        let most = room + spill
        if let line = lines.dropFirst().last(where: { depth($0, 0.5) <= most }) {
            return (min(most, depth(line, 0.65)), 0)
        }
        let fade = 0.35 * (first.upperBound - first.lowerBound)
        let isEmptyBelow = lines.count > 1 && lines[1].lowerBound - first.upperBound > fade
        let height = isEmptyBelow ? min(most, first.upperBound) : most
        return (height, min(height, fade))
    }
}
