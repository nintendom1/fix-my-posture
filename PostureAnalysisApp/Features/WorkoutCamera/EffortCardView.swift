import AdaptiveTraining
import SwiftUI

/// The open "How was that?" question about a finished item: the amount it will record and how the user rates it.
struct EffortCardState: Equatable, Identifiable {
    /// The id of the evidence the answer will record, so a retried save can't record it twice.
    let id: UUID
    let unit: DoseKind
    /// How many sets the amount stands for; more than one reads "each set".
    let setCount: Int
    /// The amount the card opened with: counted reps, the recorded amount, or 0 for a skipped item.
    let defaultAmount: Int
    var amount: Int
    /// The card asks about the optional bonus set the user took, not about a prescribed item.
    let isBonus: Bool
    /// The answer the card opens on, such as Too Hard after "Stop here" or an easier version. The user can still
    /// choose another. Closing the card without choosing, by starting the next set, records it; Skip does not.
    let preselected: EffortFeedback?

    static let maximumAmount = 999

    init(id: UUID, unit: DoseKind, setCount: Int, amount: Int, isBonus: Bool = false,
         preselected: EffortFeedback? = nil) {
        self.id = id
        self.unit = unit
        self.setCount = max(1, setCount)
        defaultAmount = max(0, amount)
        self.amount = max(0, amount)
        self.isBonus = isBonus
        self.preselected = preselected
    }

    var title: String { isBonus ? "How was the bonus?" : "How was that?" }

    /// Reps change by 1, seconds by 5.
    var step: Int { unit == .seconds ? 5 : 1 }
    var isAdjusted: Bool { amount != defaultAmount }
    /// "3 reps" or "20 s".
    var amountLabel: String { WorkAmount(kind: unit, amount: amount).description }

    mutating func adjust(by steps: Int) {
        amount = min(Self.maximumAmount, max(0, amount + steps * step))
    }
}

/// A large, tap-friendly card over the camera. It sits above the workout controls, never over them, so the next set can
/// start while it is open.
struct EffortCardView: View {
    let state: EffortCardState
    /// Say that the three answers can also be spoken.
    let showsVoiceHint: Bool
    let onAdjust: (Int) -> Void
    let onRate: (EffortFeedback) -> Void
    let onSkip: () -> Void

    var layout: WorkoutHUDLayout = .classic

    private let palette = ColorTokens.palette(for: .light)

    var body: some View {
        card.designAnchor("camera.effortCard", role: .card)
            .modifier(WorkoutCardPlacement(layout: layout, classicTop: 96, hugsBottom: false))
    }

    @ViewBuilder private var card: some View {
        if layout.kind == .split {
            wideCard
        } else {
            tallCard
        }
    }

    /// For a split's flat half: 669 pt wide and about 200 pt tall, so the title and stepper share a row and Skip sits
    /// with the ratings. It fits the room without scrolling.
    private var wideCard: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.title)
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    if showsVoiceHint {
                        Text("Or say “too hard”, “okay”, or “easy”.")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(palette.textMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                Spacer(minLength: 0)
                amountRow
            }
            HStack(spacing: layout.isTent ? 6 : 10) {
                ratingButton("Too Hard", effort: .tooHard, tint: palette.warning,
                             hint: "Rate what you just did as too hard.", identifier: "effortTooHardButton")
                ratingButton("Okay", effort: .okay, tint: palette.tabActive,
                             hint: "Rate what you just did as about right.", identifier: "effortOkayButton")
                ratingButton("Easy", effort: .easy, tint: palette.success,
                             hint: "Rate what you just did as easy.", identifier: "effortEasyButton")
                skipButton.frame(minWidth: 72, minHeight: 68)
            }
        }
        .padding(16)
        .frame(maxWidth: 580)
        .cameraCard(in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .padding(.horizontal, 16)
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(state.isBonus ? "bonusRatingCard" : "effortCard")
    }

    private var skipButton: some View {
        TapButton(action: onSkip) {
            Text("Skip")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(palette.textSecondary)
                .frame(minWidth: 72, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.tap(.control))
        .accessibilityLabel("Skip")
        .accessibilityHint("Closes this question without rating what you just did.")
        .accessibilityIdentifier("effortSkipButton")
        .designAnchor("camera.effortSkipButton", role: .control)
    }

    private var tallCard: some View {
        VStack(spacing: 14) {
            Text(state.title)
                .font(.system(size: 24, weight: .black, design: .rounded))
                .foregroundStyle(palette.textPrimary)
                .accessibilityAddTraits(.isHeader)

            amountRow

            HStack(spacing: layout.isTent ? 6 : 10) {
                ratingButton("Too Hard", effort: .tooHard, tint: palette.warning,
                             hint: "Rate what you just did as too hard.", identifier: "effortTooHardButton")
                ratingButton("Okay", effort: .okay, tint: palette.tabActive,
                             hint: "Rate what you just did as about right.", identifier: "effortOkayButton")
                ratingButton("Easy", effort: .easy, tint: palette.success,
                             hint: "Rate what you just did as easy.", identifier: "effortEasyButton")
            }

            if showsVoiceHint {
                Text("Or say “too hard”, “okay”, or “easy”.")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.textMuted)
                    .multilineTextAlignment(.center)
            }

            TapButton(action: onSkip) {
                Text("Skip")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(palette.textSecondary)
                    .frame(minWidth: 88, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.tap(.control))
            .accessibilityLabel("Skip")
            .accessibilityHint("Closes this question without rating what you just did.")
            .accessibilityIdentifier("effortSkipButton")
            .designAnchor("camera.effortSkipButton", role: .control)
        }
        .padding(layout.isTent ? 12 : 20)
        .frame(maxWidth: 360)
        .cameraCard(in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        // A tent's room already keeps 12 pt from the edge and 8 pt from the buttons.
        .padding(.horizontal, layout.isTent ? 0 : 24)
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(state.isBonus ? "bonusRatingCard" : "effortCard")
    }

    private var amountRow: some View {
        HStack(spacing: 14) {
            adjustButton(systemImage: "minus", label: "Decrease amount", steps: -1, identifier: "effortDecreaseButton")
                .disabled(state.amount == 0)
            VStack(spacing: 2) {
                Text(state.amountLabel)
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if state.setCount > 1 {
                    Text("each set")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(palette.textMuted)
                }
            }
            .frame(minWidth: layout.isTent ? 76 : 110)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Amount: \(state.amountLabel)\(state.setCount > 1 ? " each set" : "")")
            adjustButton(systemImage: "plus", label: "Increase amount", steps: 1, identifier: "effortIncreaseButton")
                .disabled(state.amount >= EffortCardState.maximumAmount)
        }
    }

    private func adjustButton(systemImage: String, label: String, steps: Int, identifier: String) -> some View {
        TapButton(action: { onAdjust(steps) }) {
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .black, design: .rounded))
                .foregroundStyle(palette.textPrimary)
                .frame(width: layout.isTent ? 44 : 52, height: layout.isTent ? 44 : 52)
                .background(CameraGlass.rowFill, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.tap(.icon))
        .accessibilityLabel(label)
        .accessibilityHint("Changes the amount by \(state.step) \(state.unit == .seconds ? "seconds" : state.step == 1 ? "rep" : "reps").")
        .accessibilityIdentifier(identifier)
        .designAnchor("camera.\(identifier)", role: .control)
    }

    private func ratingButton(_ title: String, effort: EffortFeedback, tint: Color, hint: String,
                              identifier: String) -> some View {
        let isPreselected = state.preselected == effort
        return TapButton(action: { onRate(effort) }) {
            Text(title)
                .font(.system(size: layout.isTent ? 14 : 17, weight: .black, design: .rounded))
                .foregroundStyle(palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(layout.isTent ? 0.6 : 0.8)
                // A tent's card is 213 pt wide: each button is about 59 pt, so "Too Hard" keeps only 4 pt of margin.
                .padding(.horizontal, layout.isTent ? 4 : 0)
                .frame(maxWidth: .infinity, minHeight: 68)
                .background(tint.opacity(isPreselected ? CameraGlass.selectedChoiceFillOpacity
                                                       : CameraGlass.choiceFillOpacity),
                            in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(tint, lineWidth: isPreselected ? 4 : 2))
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.tap(.card))
        .accessibilityLabel(title)
        .accessibilityHint(hint)
        .accessibilityAddTraits(isPreselected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
        .designAnchor("camera.\(identifier)", role: .control)
    }
}
