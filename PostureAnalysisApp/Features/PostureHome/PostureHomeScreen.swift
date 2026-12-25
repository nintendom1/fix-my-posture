import SwiftUI

struct PostureHomeScreen: View {
    let state: PostureHomeState
    let send: (PostureHomeIntent) -> Void

    @Environment(\.motionPolicy) private var motionPolicy
    @State private var scrollOffset: CGFloat = 0
    @State private var titleFrame: CGRect = .zero

    private let palette = ColorTokens.palette(for: .light)
    private let margin = Metrics.Spacing.screenMargin
    /// Makes the 20 pt "See all" text a 44 pt target; more above, as the first row starts 8 pt below.
    private static let seeAllOutset = EdgeInsets(top: 18, leading: 0, bottom: 7, trailing: 0)

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    tabRootHeader(compact: false)
                    if state.showsPersonaIntro {
                        PersonaIntroCard(
                            onDismiss: { send(.dismissPersonaIntro) },
                            onOpenSettings: { send(.openPersonaSettings) },
                            appearance: .light
                        )
                        .padding(.top, 14)
                    }
                    liveCard.restsClear(in: "posture.content").padding(.top, 14)
                    photoAssessmentSection.restsClear(in: "posture.content").padding(.top, 18)
                    assessmentsSection.padding(.top, 18)
                    if let errorMessage = state.errorMessage {
                        Text(errorMessage)
                            .font(HomeStyle.metadata)
                            .foregroundStyle(palette.danger)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.danger.opacity(0.12), in: RePhasePanelShape())
                    }
                }
                .padding(.horizontal, margin)
                .hardwareColumn(margin: margin)
                .padding(.top, 4)
                .padding(.bottom, 20)
                .coordinateSpace(name: "posture.content")
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: TabRootScrollOffsetPreferenceKey.self,
                            value: -proxy.frame(in: .named("posture.scroll")).minY
                        )
                    }
                }
                .designAuditScrollContent("posture")
            }
            .coordinateSpace(name: "posture.scroll")
            .scrollIndicators(.hidden)
            .designAuditScrollViewport("posture")

            if isHeaderCollapsed {
                tabRootHeader(compact: true)
                    .hardwareColumn(margin: margin)
                    .transition(.blurFade)
                    .zIndex(1)
            }
        }
        .onPreferenceChange(TabRootScrollOffsetPreferenceKey.self) { scrollOffset = $0 }
        .onPreferenceChange(TabRootTitleFramePreferenceKey.self) { titleFrame = $0 }
        .animation(motionPolicy == .reduced ? nil : .easeInOut(duration: 0.18), value: isHeaderCollapsed)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { send(.appeared) }
        .lightMenuScreen()
    }

    private var isHeaderCollapsed: Bool {
        TabRootHeaderCollapse.shouldShowCompactBar(scrollOffset: scrollOffset, titleFrame: titleFrame)
    }

    @ViewBuilder
    private func tabRootHeader(compact: Bool) -> some View {
        let header = TabRootHeader(
            title: "Posture",
            height: nil,
            alignment: .top,
            compactBarAnchor: "posture.compactBar",
            appearance: .light,
            leading: {
                Text("Posture")
                    .font(HomeStyle.homeTitle)
                    .foregroundStyle(palette.textPrimary)
                    .designAnchor("posture.title", role: .text, reference: Text("Posture").font(HomeStyle.homeTitle))
                    .frame(minHeight: 40, alignment: .center)
                    .restsClear(in: "posture.content")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 20)
                    .padding(.bottom, 4)
                    .tabRootTitleFrame(in: "posture.content")
            },
            largeTrailing: { EmptyView() },
            compactTrailing: { EmptyView() }
        )
        if compact { header.compactBar } else { header }
    }

    private var liveCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Live Posture Check")
                .font(HomeStyle.storyHeading)
                .foregroundStyle(palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .designAnchor("posture.liveTitle")

            Text("Stand in front of the camera and see your alignment measured as you move.")
                .font(HomeStyle.body)
                .foregroundStyle(palette.textPrimary)
                .lineSpacing(2)
                .frame(maxWidth: 300, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .designAnchor("posture.liveDescription")

            TapButton(action: { send(.startLiveCheck) }) {
                HStack(spacing: 6) {
                    Image(material: "videocam")
                        .font(.system(size: 22, weight: .bold))
                    Text("Start Live Check")
                }
                .frame(minHeight: HomeStyle.primaryButtonHeight)
            }
            .buttonStyle(.rePhasePrimary)
            .designAnchor("posture.liveCTA", role: .control)
            .padding(.top, 6)

            Text("Not recorded. Processed on this iPhone.")
                .font(HomeStyle.caption)
                .foregroundStyle(palette.textPrimary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, alignment: .center)
                .designAnchor("posture.livePrivacy")
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RePhasePanelShape()
                .fill(RePhaseColors.heroGradient)
                .overlay(alignment: .topTrailing) {
                    Circle()
                        .fill(.white.opacity(0.25))
                        .frame(width: 180, height: 180)
                        .offset(x: 50, y: -60)
                        .allowsHitTesting(false)
                }
        }
        .clipShape(RePhasePanelShape())
        .overlay(RePhasePanelShape().stroke(Color.white, lineWidth: 1))
        .designAnchor("posture.liveCard")
    }

    private var photoAssessmentSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Photo Assessment")
                .font(HomeStyle.sectionHeading)
                .foregroundStyle(palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .designAnchor("posture.photoAssessment")

            HStack(spacing: 10) {
                photoTile(
                    title: "Take Photo",
                    subtitle: "Front or side view",
                    icon: "photo_camera",
                    anchor: "posture.takePhoto"
                ) {
                    send(.takePhoto)
                }
                photoTile(
                    title: "Choose Photo",
                    subtitle: "From your library",
                    icon: "photo_library",
                    anchor: "posture.choosePhoto"
                ) {
                    send(.choosePhoto)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func photoTile(
        title: String,
        subtitle: String,
        icon: String,
        anchor: String,
        action: @escaping () -> Void
    ) -> some View {
        TapButton(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Image(material: icon)
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(RePhaseColors.buttonStart)
                Text(title)
                    .font(HomeStyle.sans(.subheadline, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
                Text(subtitle)
                    .font(HomeStyle.caption)
                    .foregroundStyle(palette.textMuted)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 109, maxHeight: .infinity, alignment: .topLeading)
            .homeGlass(opacity: 0.6)
            .contentShape(RePhasePanelShape())
            .designAnchor(anchor, role: .control)
        }
        .buttonStyle(.tap(.card))
    }

    private var assessmentsSection: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Assessments")
                    .font(HomeStyle.sectionHeading)
                    .foregroundStyle(palette.textPrimary)
                    .designAnchor("posture.assessments")
                Spacer()
                TapButton(action: { send(.openHistory) }) {
                    Text("See all").tapArea(Self.seeAllOutset)
                }
                .font(HomeStyle.button)
                .foregroundStyle(palette.tabPostureActive)
                .buttonStyle(.tap(.control))
                .accessibilityIdentifier("postureSeeAllButton")
                .designAnchor("posture.seeAll", role: .control)
                .padding(Self.seeAllOutset.negated)
            }
            .restsClear(in: "posture.content")

            if state.assessments.isEmpty {
                EmptyStateTile(
                    title: "No assessments yet",
                    message: "Take or import a standing photo to start tracking geometric changes.",
                    icon: "figure.stand",
                    appearance: .light
                )
            } else {
                ForEach(Array(state.assessments.prefix(3).enumerated()), id: \.element.id) { index, row in
                    let anchor: String? = switch index {
                    case 0: "posture.assessment.latest"
                    case 1: "posture.assessment.side"
                    case 2: "posture.assessment.baseline"
                    default: nil
                    }
                    assessmentRow(row, anchor: anchor)
                        .restsClear(in: "posture.content")
                }
            }
        }
    }

    private func assessmentRow(_ row: PostureHomeAssessmentRow, anchor: String?) -> some View {
        TapButton(action: { send(.openAssessment(row.id)) }) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(RePhaseColors.memoryGlass.opacity(0.6))
                    StripedThumbnail()
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .frame(width: 48, height: 60)

                VStack(alignment: .leading, spacing: 2) {
                    Text(row.dateLabel)
                        .font(HomeStyle.sans(.body, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                    Text(row.viewLabel)
                        .font(HomeStyle.metadata)
                        .foregroundStyle(palette.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if row.isBaseline {
                    Text("Baseline")
                        .font(HomeStyle.caption)
                        .foregroundStyle(palette.textPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(RePhaseColors.mint.opacity(0.55), in: Capsule())
                }
                Image(material: "chevron_right")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(palette.textSubtle)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 80)
            .homeGlass(opacity: 0.6)
            .contentShape(RePhasePanelShape())
            .modifier(OptionalPostureAnchor(name: anchor))
        }
        .buttonStyle(.tap(.card))
        .contextMenu {
            Button {
                send(.setBaseline(id: row.id, isBaseline: !row.isBaseline))
            } label: {
                Label(row.isBaseline ? "Remove Baseline" : "Set as Baseline", systemImage: row.isBaseline ? "star.slash" : "star")
            }
            Button(role: .destructive) { send(.deleteAssessment(id: row.id)) } label: {
                Label("Delete Assessment", systemImage: "trash")
            }
        }
        .accessibilityIdentifier("postureAssessmentRow_\(row.id.uuidString)")
    }
}

private struct StripedThumbnail: View {
    var body: some View {
        Canvas { context, size in
            var x: CGFloat = -size.height
            while x < size.width + size.height {
                var path = Path()
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                context.stroke(path, with: .color(RePhaseColors.sentimentalBlue.opacity(0.45)), lineWidth: 6)
                x += 12
            }
        }
    }
}

private struct OptionalPostureAnchor: ViewModifier {
    let name: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let name { content.designAnchor(name, role: .control) }
        else { content }
    }
}

struct PostureHistoryScreen: View {
    let state: PostureHomeState
    let send: (PostureHomeIntent) -> Void

    @Environment(\.dismiss) private var dismiss
    private let palette = ColorTokens.palette(for: .light)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TapButton(cue: .menuBack, action: { dismiss() }) {
                    Label("Posture", systemImage: "chevron.left")
                        .font(HomeStyle.button)
                        .foregroundStyle(palette.tabPostureActive)
                }
                .buttonStyle(.tap(.control))
                .frame(minHeight: 44, alignment: .leading)

                Text("Assessments")
                    .font(HomeStyle.homeTitle)
                    .foregroundStyle(palette.textPrimary)

                if state.assessments.isEmpty {
                    EmptyStateTile(title: "No assessments saved", message: "Take or import a standing photo to begin.", icon: "figure.stand",
                                   appearance: .light)
                } else {
                    ForEach(state.assessments) { row in
                        historyRow(row)
                    }
                }
            }
            .padding(.horizontal, Metrics.Spacing.screenMargin)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .toolbar(.hidden, for: .navigationBar)
        .lightMenuScreen()
    }

    private func historyRow(_ row: PostureHomeAssessmentRow) -> some View {
        TapButton(action: { send(.openAssessment(row.id)) }) {
            HStack(spacing: 12) {
                StripedThumbnail()
                    .frame(width: 48, height: 60)
                    .background(RePhaseColors.memoryGlass.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.dateLabel).font(HomeStyle.sans(.body, weight: .medium)).foregroundStyle(palette.textPrimary)
                    Text(row.viewLabel).font(HomeStyle.metadata).foregroundStyle(palette.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if row.isBaseline { Text("Baseline").font(HomeStyle.caption).foregroundStyle(palette.tabPostureActive) }
                Image(systemName: "chevron.right").foregroundStyle(palette.textSubtle)
            }
            .padding(12)
            .homeGlass(opacity: 0.6)
            .contentShape(RePhasePanelShape())
        }
        .buttonStyle(.tap(.card))
        .contextMenu {
            Button { send(.setBaseline(id: row.id, isBaseline: !row.isBaseline)) } label: {
                Label(row.isBaseline ? "Remove Baseline" : "Set as Baseline", systemImage: row.isBaseline ? "star.slash" : "star")
            }
            Button(role: .destructive) { send(.deleteAssessment(id: row.id)) } label: {
                Label("Delete Assessment", systemImage: "trash")
            }
        }
    }
}
