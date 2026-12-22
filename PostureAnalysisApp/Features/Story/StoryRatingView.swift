import StoryProgress
import SwiftUI
import UIKit

/// What the rating screen has revealed so far: seven dots one by one, then the letter, then the highlights.
struct StoryRatingReveal: Equatable {
    static let dotCount = 7

    private(set) var dots = 0
    private(set) var showsLetter = false
    private(set) var showsHighlights = false

    var isFinished: Bool { dots == Self.dotCount && showsLetter && showsHighlights }

    mutating func step() {
        if dots < Self.dotCount {
            dots += 1
        } else if !showsLetter {
            showsLetter = true
        } else {
            showsHighlights = true
        }
    }

    /// A tap finishes the animation; once it is finished, a tap means continue.
    mutating func tap() -> Bool {
        guard !isFinished else { return true }
        dots = Self.dotCount
        showsLetter = true
        showsHighlights = true
        return false
    }
}

/// The words of the rating screen. Facts only: no praise, no scolding, no hint of what a score unlocks.
enum StoryRatingText {
    static func days(_ score: Int) -> String { "\(score) of \(StoryRatingReveal.dotCount) days" }

    static func kind(_ kind: StoryHighlight.Kind) -> String {
        switch kind {
        case .record: return "New record"
        case .bestSet: return "Best set"
        }
    }

    /// Which of the seven dots are filled: by day when the week's days are known, else the first `score`.
    static func filledDots(_ rating: StoryWeekRating) -> [Bool] {
        (0..<StoryRatingReveal.dotCount).map { index in
            guard rating.dayKeys.indices.contains(index) else { return index < rating.score }
            return rating.creditedDayKeys.contains(rating.dayKeys[index])
        }
    }

    /// What VoiceOver reads for the whole screen.
    static func summary(_ rating: StoryWeekRating, highlights: [StoryHighlight]) -> String {
        var parts = [days(rating.score)]
        if let grade = rating.grade { parts.append("Grade \(grade)") }
        parts += highlights.prefix(3).map { "\($0.exerciseName), \($0.setSummary), \(kind($0.kind))" }
        return parts.joined(separator: ". ")
    }
}

/// The weekly rating, over the blurred gym without the companion.
struct StoryRatingView: View {
    let rating: StoryWeekRating
    let highlights: [StoryHighlight]
    private let audio: (any AudioDirecting)?
    let onContinue: () -> Void

    init(rating: StoryWeekRating, highlights: [StoryHighlight], audio: (any AudioDirecting)? = nil,
         onContinue: @escaping () -> Void) {
        self.rating = rating
        self.highlights = highlights
        self.audio = audio
        self.onContinue = onContinue
    }

    @Environment(\.effectiveReduceMotion) private var reduceMotion
    @Environment(\.windowShape) private var windowShape
    @Environment(\.windowChrome) private var windowChrome
    @ScaledMetric(relativeTo: .largeTitle) private var letterSize: CGFloat = 96
    @State private var reveal = StoryRatingReveal()
    @State private var playedFanfare = false

    private var revealsInstantly: Bool { reduceMotion || UIAccessibility.isVoiceOverRunning }

    private var shown: StoryRatingReveal {
        guard revealsInstantly else { return reveal }
        var all = reveal
        _ = all.tap()
        return all
    }

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .global)
            let layout = StoryRatingLayout.make(
                frame: frame, chrome: windowChrome.fitted(size: CGSize(width: frame.maxX, height: frame.maxY),
                                                          safeInsets: EdgeInsets(), shape: windowShape))
            ZStack(alignment: .topLeading) {
                ScrollView {
                    content(origin: frame.origin)
                        .frame(maxWidth: layout.maxContentWidth)
                        .padding(.horizontal, HomeStyle.margin)
                        .padding(.vertical, HomeStyle.sectionSpacing)
                        .padding(.leading, layout.leadingReserve)
                        .frame(maxWidth: .infinity, minHeight: max(0, proxy.size.height - layout.bottomReserve))
                        .contentShape(Rectangle())
                        .onTapGesture { advance() }
                        .coordinateSpace(name: "rating.content")
                        .designAuditScrollContent("rating")
                }
                .scrollBounceBehavior(.basedOnSize)
                // Keeps the card on the upright half of a laptop.
                .frame(height: max(0, proxy.size.height - layout.bottomReserve))
                .designAuditScrollViewport("rating")
                continueButton(layout.continueButton)
            }
        }
        .background { GymBackdrop(focus: 0).ignoresSafeArea() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StoryRatingText.summary(rating, highlights: highlights))
        .accessibilityHint(StoryAccessibility.continueHint)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { advance() }
        .accessibilityIdentifier("story.rating")
        .preferredColorScheme(.light)
        // Every way the letter can appear (in turn, on a tap, or at once) starts the fanfare, once.
        .onChange(of: shown.showsLetter, initial: true) { _, showsLetter in
            guard showsLetter, rating.grade != nil, !playedFanfare else { return }
            playedFanfare = true
            audio?.playFanfare(.gradeReveal)
        }
        .task { await play() }
    }

    /// On a laptop's flat half, under the card. Empty elsewhere; VoiceOver has the whole screen's own action.
    private func continueButton(_ rect: CGRect) -> some View {
        TapButton(cue: .menuSelect, action: advance) {
            Text("Continue")
                .frame(maxWidth: .infinity, minHeight: rect.height)
        }
        .buttonStyle(.rePhasePrimary)
        .frame(width: rect.width, height: rect.height)
        .designAnchor("rating.continue", role: .control)
        .environment(\.designAuditIgnoresControls, rect.isEmpty)
        .offset(x: rect.minX, y: rect.minY)
        .opacity(rect.isEmpty ? 0 : 1)
        .allowsHitTesting(!rect.isEmpty)
        .accessibilityHidden(true)
    }

    private func content(origin: CGPoint) -> some View {
        VStack(spacing: HomeStyle.sectionSpacing) {
            VStack(spacing: HomeStyle.tightSpacing) {
                // At the largest text the card starts at the top, where a side camera can sit on the dots.
                dots.restsClear(in: "rating.content", origin: origin)
                Text(StoryRatingText.days(rating.score))
                    .font(HomeStyle.sectionHeading)
                    .foregroundStyle(HomeStyle.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .designAnchor("rating.days", role: .text,
                                  reference: Text(StoryRatingText.days(rating.score)).font(HomeStyle.sectionHeading))
                if let grade = rating.grade {
                    Text(grade)
                        .font(.system(size: letterSize, design: .serif))
                        .foregroundStyle(HomeStyle.ink)
                        .designAnchor("rating.letter", role: .text,
                                      reference: Text(grade).font(.system(size: letterSize, design: .serif)))
                        .opacity(shown.showsLetter ? 1 : 0)
                        .scaleEffect(shown.showsLetter ? 1 : 1.25)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .rePhasePanel()

            if !highlights.isEmpty {
                VStack(spacing: HomeStyle.tightSpacing) {
                    ForEach(Array(highlights.prefix(3).enumerated()), id: \.offset) { index, highlight in
                        row(highlight, index: index).designAnchor("rating.row.\(index)", role: .text)
                    }
                }
                .opacity(shown.showsHighlights ? 1 : 0)
            }
        }
    }

    private var dots: some View {
        let filled = StoryRatingText.filledDots(rating)
        return HStack(spacing: 10) {
            ForEach(filled.indices, id: \.self) { index in
                Circle()
                    .fill(filled[index] && index < shown.dots ? HomeStyle.ink : Color.white.opacity(0.7))
                    .overlay(Circle().stroke(HomeStyle.muted, lineWidth: 1.5))
                    .frame(width: 26, height: 26)
            }
        }
        .designAnchor("rating.dots", role: .card)
    }

    private func row(_ highlight: StoryHighlight, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(StoryRatingText.kind(highlight.kind))
                .font(HomeStyle.caption)
                .foregroundStyle(HomeStyle.muted)
                .designAnchor("rating.row.\(index).kind", role: .text,
                              reference: Text(StoryRatingText.kind(highlight.kind)).font(HomeStyle.caption))
            Text(highlight.exerciseName)
                .font(HomeStyle.serif(.title3))
                .foregroundStyle(HomeStyle.ink)
                .designAnchor("rating.row.\(index).name", role: .text,
                              reference: Text(highlight.exerciseName).font(HomeStyle.serif(.title3)))
            Text(highlight.setSummary)
                .font(HomeStyle.body)
                .foregroundStyle(HomeStyle.ink)
                .designAnchor("rating.row.\(index).summary", role: .text,
                              reference: Text(highlight.setSummary).font(HomeStyle.body))
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .homeGlass(blurred: true, opacity: 0.6)
    }

    private func advance() {
        guard !revealsInstantly else { return onContinue() }
        if reveal.tap() { onContinue() }
    }

    private func play() async {
        guard !revealsInstantly else {
            if rating.grade != nil { audio?.play(.gradeReveal) }
            return
        }
        let filled = StoryRatingText.filledDots(rating)
        while !reveal.isFinished {
            let pause = reveal.dots < StoryRatingReveal.dotCount ? 0.22 : 0.45
            try? await ActiveSleep.sleep(seconds: pause)
            // A tap may have finished the screen while this slept.
            if Task.isCancelled || reveal.isFinished { return }
            let dotsBefore = reveal.dots
            let letterBefore = reveal.showsLetter
            withAnimation(.easeOut(duration: 0.25).freezingWhenInactive) { reveal.step() }
            if reveal.dots > dotsBefore, filled[dotsBefore] { audio?.play(.scorePoint) }
            if reveal.showsLetter, !letterBefore, rating.grade != nil { audio?.play(.gradeReveal) }
        }
    }
}
