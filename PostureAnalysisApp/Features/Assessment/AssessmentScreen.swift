import SwiftUI

struct AssessmentScreen: View {
    let viewModel: AssessmentViewModel
    var showsToolbarMenu = true

    @Environment(\.dismiss) private var dismiss
    @State private var showLandmarkEditor = false
    @State private var showDeveloperDiagnostics = false

    private let palette = ColorTokens.palette(for: .light)

    init(viewModel: AssessmentViewModel, showsToolbarMenu: Bool = true) {
        self.viewModel = viewModel
        self.showsToolbarMenu = showsToolbarMenu
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                titleBlock
                reportPhoto
                measurements
                Text(viewModel.state.notice)
                    .font(HomeStyle.caption)
                    .foregroundStyle(palette.textSubtle)
                    .lineSpacing(2)
                if let message = viewModel.state.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(palette.danger)
                }
            }
            .padding(.horizontal, Metrics.Spacing.screenMargin)
            .padding(.top, 0)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .toolbar(.hidden, for: .navigationBar)
        .lightMenuScreen()
        .sheet(isPresented: $showLandmarkEditor) {
            if let image = viewModel.image {
                LandmarkEditingView(
                    pose: Binding(
                        get: { viewModel.assessment.pose },
                        set: { viewModel.saveEditedPose($0) }
                    ),
                    image: image,
                    onSave: { pose in
                        viewModel.saveEditedPose(pose)
                        showLandmarkEditor = false
                    },
                    onCancel: { showLandmarkEditor = false }
                )
                .dockAwareSheet()
            } else {
                ContentUnavailableView("Photo Unavailable", systemImage: "photo")
                    .lightMenuScreen()
                    .dockAwareSheet()
            }
        }
        .sheet(isPresented: $showDeveloperDiagnostics) {
            DeveloperDebugView(assessment: viewModel.assessment, processingDuration: 0)
                .dockAwareSheet()
        }
    }

    private var header: some View {
        HStack {
            TapButton(cue: .menuBack, action: { dismiss() }) {
                HStack(spacing: 2) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 30, weight: .medium))
                    Text("Posture")
                        .font(HomeStyle.button)
                }
                    .foregroundStyle(palette.tabPostureActive)
                    .frame(minWidth: 92, minHeight: 36, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.tap(.control))
            .alignmentGuide(.leading) { $0[.leading] + 6 }
            .designAnchor("assessment.back")
            .frame(minHeight: 44, alignment: .leading)

            Spacer()
            if showsToolbarMenu {
                Menu {
                    Button { showLandmarkEditor = true } label: {
                        Label("Edit Points", systemImage: "pencil")
                    }
                    Button { showDeveloperDiagnostics = true } label: {
                        Label("Developer Diagnostics", systemImage: "ladybug")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(palette.tabPostureActive)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Assessment options")
            }
        }
        .frame(minHeight: 44)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(viewModel.state.dateText)
                .font(HomeStyle.serif(.title))
                .foregroundStyle(palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .designAnchor("assessment.date")
            Text(viewModel.state.viewComparisonText)
                .font(HomeStyle.body)
                .foregroundStyle(palette.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .designAnchor("assessment.view")
        }
    }

    private var reportPhoto: some View {
        PostureReportView(
            image: viewModel.image,
            pose: displayPose,
            view: viewModel.assessment.view,
            measurements: viewModel.assessment.measurements,
            sourcePose: viewModel.assessment.pose,
            horizonContext: viewModel.assessment.horizonContext,
            referenceProvider: viewModel.referenceProvider,
            imageHeight: 330,
            imageCornerRadius: 28,
            showsReportControls: false
        )
        .overlay(alignment: .bottomTrailing) {
            TapButton(action: { showLandmarkEditor = true }) {
                Label("Adjust points", systemImage: "pencil")
                    .font(HomeStyle.sans(.subheadline, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
                    .padding(.horizontal, 12.5)
                    .frame(minHeight: 38)
                    .background(RePhaseColors.porcelain.opacity(0.9), in: Capsule())
                    .designAnchor("assessment.adjustPoints")
            }
            .buttonStyle(.tap(.control))
            .padding(.trailing, 12)
            .padding(.bottom, 12)
        }
        .designAnchor("assessment.photo")
    }

    private var displayPose: BodyPose {
        guard let image = viewModel.image else { return viewModel.assessment.pose }
        return ImageNormalizer.mapPoseToOrientation(viewModel.assessment.pose, orientation: image.imageOrientation)
    }

    private var measurements: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Measurements")
                .font(HomeStyle.sectionHeading)
                .foregroundStyle(palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .designAnchor("assessment.measurements")
                .padding(.bottom, 3)

            ForEach(Array(viewModel.state.measurements.enumerated()), id: \.element.id) { index, row in
                // Side by side, or stacked when that doesn't fit (large text sizes).
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 10) {
                        measurementName(row)
                        Spacer(minLength: 0)
                        measurementValue(row, alignment: .trailing)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        measurementName(row)
                        measurementValue(row, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                .overlay(alignment: .bottom) {
                    if index < viewModel.state.measurements.count - 1 {
                        Rectangle().fill(RePhaseColors.mutedInk.opacity(0.18)).frame(height: 1)
                    }
                }
                .modifier(AssessmentRowAnchor(name: row.id == .headTiltAngle ? "assessment.headTilt" : row.id == .shoulderLineAngle ? "assessment.shoulderLine" : row.id == .torsoLateralDeviation ? "assessment.torsoDeviation" : row.id == .hipLineAngle ? "assessment.hipLine" : nil))
            }
        }
    }

    private func measurementName(_ row: AssessmentMeasurementRow) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(row.name)
                .font(HomeStyle.sans(.subheadline, weight: .medium))
                .foregroundStyle(palette.textPrimary)
            if let baselineText = row.baselineText {
                Text(baselineText)
                    .font(HomeStyle.caption)
                    .foregroundStyle(palette.textSubtle)
                    .modifier(AssessmentRowAnchor(name: baselineAnchor(for: row.id)))
            }
        }
    }

    private func measurementValue(_ row: AssessmentMeasurementRow, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(row.valueText)
                .font(HomeStyle.serif(.body, weight: .medium))
                .foregroundStyle(palette.textPrimary)
                .modifier(AssessmentRowAnchor(name: valueAnchor(for: row.id)))
            if let deltaText = row.deltaText {
                Text(deltaText)
                    .font(HomeStyle.caption)
                    .foregroundStyle(palette.tabPostureActive)
                    .modifier(AssessmentRowAnchor(name: deltaAnchor(for: row.id)))
            }
        }
    }

    private func valueAnchor(for id: MeasurementID) -> String? {
        switch id {
        case .headTiltAngle: return "assessment.headTilt.value"
        case .shoulderLineAngle: return "assessment.shoulderLine.value"
        case .torsoLateralDeviation: return "assessment.torsoDeviation.value"
        case .hipLineAngle: return "assessment.hipLine.value"
        default: return nil
        }
    }

    private func deltaAnchor(for id: MeasurementID) -> String? {
        switch id {
        case .headTiltAngle: return "assessment.headTilt.delta"
        case .shoulderLineAngle: return "assessment.shoulderLine.delta"
        case .torsoLateralDeviation: return "assessment.torsoDeviation.delta"
        case .hipLineAngle: return "assessment.hipLine.delta"
        default: return nil
        }
    }

    private func baselineAnchor(for id: MeasurementID) -> String? {
        switch id {
        case .headTiltAngle: return "assessment.headTilt.baseline"
        case .shoulderLineAngle: return "assessment.shoulderLine.baseline"
        case .torsoLateralDeviation: return "assessment.torsoDeviation.baseline"
        case .hipLineAngle: return "assessment.hipLine.baseline"
        default: return nil
        }
    }
}

private struct AssessmentRowAnchor: ViewModifier {
    let name: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let name { content.designAnchor(name) }
        else { content }
    }
}
