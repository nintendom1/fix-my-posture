import SwiftUI

struct RoutinesScreen: View {
    let state: RoutinesState
    let send: (RoutinesIntent) -> Void

    @Environment(\.motionPolicy) private var motionPolicy
    @State private var tabRootScrollOffset: CGFloat = 0
    @State private var tabRootTitleFrame: CGRect = .zero

    private var palette: ColorPalette { ColorTokens.palette(for: .light) }

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        tabRootHeader(compact: false)
                        Text("Exercises in order, with your own sets and reps.")
                            .font(HomeStyle.body)
                            .foregroundStyle(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
                            .designAnchor("routines.subtitle")
                    }

                    ForEach(Array(state.routines.enumerated()), id: \.element.id) { index, routine in
                        routineCard(routine, index: index).restsClear(in: "routines.content")
                    }

                    createRoutineTile.restsClear(in: "routines.content")

                    if !state.starterRoutines.isEmpty {
                        SectionHeader(title: "Starter routines", appearance: .light)
                        ForEach(Array(state.starterRoutines.enumerated()), id: \.element.id) { index, routine in
                            routineCard(routine, index: index).restsClear(in: "routines.content")
                        }
                    }
                }
                .padding(.horizontal, Metrics.Spacing.screenMargin)
                .hardwareColumn(margin: Metrics.Spacing.screenMargin)
                .padding(.top, 4)
                .padding(.bottom, 20)
                .coordinateSpace(name: "routines.content")
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: TabRootScrollOffsetPreferenceKey.self,
                            value: -proxy.frame(in: .named("routines.scroll")).minY
                        )
                    }
                }
                .designAuditScrollContent("routines")
            }
            .coordinateSpace(name: "routines.scroll")
            .scrollIndicators(.hidden)
            .designAuditScrollViewport("routines")

            if isTabRootHeaderCollapsed {
                tabRootHeader(compact: true)
                    .hardwareColumn(margin: Metrics.Spacing.screenMargin)
                    .transition(.blurFade)
                    .zIndex(1)
            }
        }
        .rePhaseMenuScreen()
        .toolbar(.hidden, for: .navigationBar)
        .onPreferenceChange(TabRootScrollOffsetPreferenceKey.self) { tabRootScrollOffset = $0 }
        .onPreferenceChange(TabRootTitleFramePreferenceKey.self) { tabRootTitleFrame = $0 }
        .animation(motionPolicy == .reduced ? nil : .easeInOut(duration: 0.18), value: isTabRootHeaderCollapsed)
        .onAppear { send(.appeared) }
        .alert("Delete routine?", isPresented: deleteConfirmationBinding) {
            Button("Delete", role: .destructive) { send(.confirmDelete) }
            Button("Cancel", role: .cancel) { send(.cancelDelete) }
        } message: {
            Text("This routine will be removed from your saved routines.")
        }
    }

    private var isTabRootHeaderCollapsed: Bool {
        TabRootHeaderCollapse.shouldShowCompactBar(
            scrollOffset: tabRootScrollOffset,
            titleFrame: tabRootTitleFrame
        )
    }

    @ViewBuilder
    private func tabRootHeader(compact: Bool) -> some View {
        let header = TabRootHeader(
            title: "Routines",
            height: nil,
            alignment: .bottom,
            compactBarAnchor: "routines.compactBar",
            appearance: .light,
            leading: {
                Text("Routines")
                    .font(HomeStyle.homeTitle)
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minHeight: 40, alignment: .leading)
                    .designAnchor("routines.title", role: .text, reference: Text("Routines").font(HomeStyle.homeTitle),
                                  singleLine: true)
                    .restsClear(in: "routines.content")
                    .tabRootTitleFrame(in: "routines.content")
                    .padding(.top, 20)
            },
            largeTrailing: { createRoutineButton(anchor: "routines.create") },
            compactTrailing: { createRoutineButton(anchor: "routines.compactBar.create") }
        )
        if compact { header.compactBar } else { header }
    }

    private func createRoutineButton(anchor: String) -> some View {
        TapButton(action: { send(.createRoutine) }) {
            Image(material: "add")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(RePhaseColors.buttonGradient, in: Circle())
                .contentShape(Circle())
                .designAnchor(anchor, role: .control)
        }
        .buttonStyle(.tap(.icon))
        .accessibilityLabel("New routine")
    }

    private var createRoutineTile: some View {
        TapButton(action: { send(.createRoutine) }) {
            VStack(spacing: 4) {
                Image(material: "add_circle")
                    .font(.system(size: 28, weight: .regular, design: .rounded))
                    .foregroundStyle(palette.tabActive)
                Text("Create Routine")
                    .font(HomeStyle.button)
                    .foregroundStyle(palette.textPrimary)
                Text("Pick exercises, then drag to reorder.")
                    .font(HomeStyle.metadata)
                    .foregroundStyle(palette.textMuted)
                    .multilineTextAlignment(.center)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 120)
            .background(RePhasePanelShape().fill(Color.white.opacity(0.35)))
            .overlay {
                RePhasePanelShape()
                    .stroke(palette.tabActive.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [7, 6]))
            }
            .contentShape(RePhasePanelShape())
            .designAnchor("routines.emptyState", role: .control)
        }
        .buttonStyle(.tap(.card))
        .accessibilityLabel("Create Routine")
    }

    private var deleteConfirmationBinding: Binding<Bool> {
        Binding(
            get: { state.showsDeleteConfirmation },
            set: { isPresented in
                if !isPresented { send(.cancelDelete) }
            }
        )
    }

    private func cardAnchor(for routine: RoutineCardPresentation, index: Int) -> String {
        if routine.isBuiltIn {
            switch routine.name {
            case "Upper Body": return "routines.starter.upperBody"
            default: return "routines.starter.\(index)"
            }
        }
        switch routine.name {
        case "Upper Body": return "routines.card.upperBody"
        case "Quick Strength": return "routines.card.quickStrength"
        case "Legs & Push": return "routines.card.legsPush"
        default: return "routines.card.\(index)"
        }
    }

    private func routineCard(_ routine: RoutineCardPresentation, index: Int) -> some View {
        RoutineCardView(
            routine: routine,
            anchor: cardAnchor(for: routine, index: index),
            open: { send(.open(routine.id)) },
            start: { send(.start(routine.id)) },
            edit: { send(.edit(routine.id)) },
            duplicate: { send(.duplicate(routine.id)) },
            delete: { send(.requestDelete(routine.id)) }
        )
    }
}

private struct RoutineCardView: View {
    /// Makes the 36 by 32 pt actions menu a 44 pt target.
    static let menuOutset = EdgeInsets(top: 6, leading: 4, bottom: 6, trailing: 4)

    let routine: RoutineCardPresentation
    let anchor: String
    let open: () -> Void
    let start: () -> Void
    let edit: () -> Void
    let duplicate: () -> Void
    let delete: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var palette: ColorPalette { ColorTokens.palette(for: .light) }

    private var footerLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: 8))
    }

    private var cardHeight: CGFloat {
        let rows = max(1, Int(ceil(Double(routine.exerciseNames.count) / 3.0)))
        return 180 + CGFloat(max(0, rows - 1) * 31)
    }

    var body: some View {
        TapButton(action: open) {
            VStack(spacing: 10) {
                HStack {
                    Text(routine.name)
                        .font(HomeStyle.sectionHeading)
                        .foregroundStyle(palette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 32, alignment: .leading)
                    Spacer(minLength: 36)
                }

                Text(routine.summary)
                    .font(HomeStyle.body)
                    .foregroundStyle(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 17, alignment: .leading)

                RoutineTagFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(Array(routine.exerciseNames.enumerated()), id: \.offset) { _, name in
                        Text(name)
                            .font(HomeStyle.caption)
                            .foregroundStyle(palette.textPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(RePhaseColors.memoryGlass.opacity(0.7), in: Capsule())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 0)

                // The hidden copy of the Start button keeps the label and the overlaid button apart at any text size.
                // At accessibility sizes the label takes its own line above the button.
                footerLayout {
                    if let lastDoneLabel = routine.lastDoneLabel {
                        Text(lastDoneLabel)
                            .font(HomeStyle.caption)
                            .foregroundStyle(palette.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Spacer(minLength: 0)
                    }
                    RoutineStartLabel()
                        .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, alignment: .trailing)
                        .hidden()
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, minHeight: cardHeight, alignment: .topLeading)
            .rePhasePanel()
            .contentShape(RePhasePanelShape())
            .designAnchor(anchor, role: .control)
        }
        .buttonStyle(.tap(.card))
        .overlay(alignment: .topTrailing) {
            Menu {
                ForEach(routine.menuActions, id: \.self) { action in
                    switch action {
                    case .edit:
                        Button(action.title, action: edit)
                    case .duplicate:
                        Button(action.title, systemImage: "doc.on.doc", action: duplicate)
                    case .duplicateToEdit:
                        Button(action.title, systemImage: "doc.on.doc", action: edit)
                    case .delete:
                        Button(action.title, systemImage: "trash", role: .destructive, action: delete)
                    }
                }
            } label: {
                Image(material: "more_horiz")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.textMuted)
                    .frame(width: 36, height: 32)
                    .tapArea(RoutineCardView.menuOutset)
            }
            .accessibilityLabel("Routine actions")
            .designAuditTapTarget()
            .designAnchor("\(anchor).menu", role: .control)
            .padding(RoutineCardView.menuOutset.negated)
            .padding(.top, 19)
            .padding(.trailing, 10)
        }
        .overlay(alignment: .bottomTrailing) {
            RoutineStartButton(action: start)
                .disabled(!routine.canStart)
                .opacity(routine.canStart ? 1 : 0.55)
                .designAnchor("\(anchor).start", role: .control)
                .padding(RoutineStartButton.outset.negated)
                .padding(.trailing, 12)
                .padding(.bottom, 14)
        }
    }
}

private struct RoutineStartLabel: View {
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "play.fill")
                .font(.system(size: 15, weight: .bold))
            Text("Start")
                .font(HomeStyle.button)
        }
        .foregroundStyle(RePhaseColors.ink)
        .padding(.horizontal, 16)
        .frame(minHeight: 40)
        .background(RePhaseColors.startButtonGradient, in: RePhaseButtonShape())
    }
}

private struct RoutineStartButton: View {
    /// Makes the 40 pt tall button a 44 pt target; the card takes it off again.
    static let outset = EdgeInsets.vertical(2)

    let action: () -> Void

    var body: some View {
        TapButton(action: action) { RoutineStartLabel().tapArea(Self.outset) }
            .buttonStyle(.tap(.control))
            .accessibilityLabel("Start routine")
    }
}

private struct RoutineTagFlowLayout: Layout {
    let horizontalSpacing: CGFloat
    let verticalSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? x, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
