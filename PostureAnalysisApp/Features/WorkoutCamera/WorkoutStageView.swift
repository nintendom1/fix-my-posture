import AVFoundation
import SwiftUI

/// The camera preview and everything drawn over it. The app and the design fixture both use it, so they cannot drift.
/// Every layer sizes from the container it is given.
struct WorkoutStageView<Preview: View>: View {
    let visual: WorkoutVisualState
    let exercise: ExerciseDefinition?
    let overlay: WorkoutOverlayState?
    let ghostFitOverlay: WorkoutOverlayState?
    let guideMetrics: GuideMetrics?
    let thresholds: [BodySide: ArmThresholds]
    /// Progress of the hold ring while a Start hold is under way; nil hides it.
    let holdProgress: () -> Double?
    let tip: CoachingTip?
    let hudRects: [CGRect]
    /// The body and motion envelope, for a container of the given size.
    let tipProtectedRects: (CGSize) -> [CGRect]
    /// The picture the camera is giving, as applied and acknowledged, never the one the window wants. The contents take
    /// this shape and cover the stage; every overlay keeps its aspect-fit math inside it.
    var picture: CameraPictureShape = .standard
    /// Width over height of that picture.
    var pictureAspect: CGFloat = 9.0 / 16.0
    /// The part of the stage that nothing covers, for the ghost's standing spot; nil is all of it.
    var ghostClear: CGRect? = nil
    @ViewBuilder let preview: () -> Preview

    @Environment(\.windowShape) private var windowShape

    var body: some View {
        GeometryReader { geo in
            let size = WorkoutStageFill.contentSize(picture: picture, aspect: pictureAspect, stage: geo.size,
                                                    window: windowShape)
            let origin = CGPoint(x: (geo.size.width - size.width) / 2, y: (geo.size.height - size.height) / 2)
            ZStack {
                ZStack {
                    pictureContents(size: size, clear: ghostClear?.offsetBy(dx: -origin.x, dy: -origin.y))
                }
                .frame(width: size.width, height: size.height)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)

                // Tips sit inside the visible stage, so they are laid out against it, not the cropped picture.
                WorkoutTipOverlayView(tip: tip,
                                      protectedRects: tipProtectedRects(size).map { $0.offsetBy(dx: origin.x, dy: origin.y) },
                                      hudRects: hudRects,
                                      borderTint: visual.primary == .tip ? CameraGlass.warning : nil)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }

    @ViewBuilder
    private func pictureContents(size: CGSize, clear: CGRect?) -> some View {
        ZStack {
            preview()

                if visual.overlay == .ghostDemo, let exercise {
                    WorkoutGhostOverlayView(liveOverlay: overlay,
                                            fitOverlay: ghostFitOverlay,
                                            metrics: guideMetrics,
                                            motion: exercise.guide.motion,
                                            cameraView: exercise.cameraView,
                                            clear: clear)
                        .id(exercise.id)
                        .frame(width: size.width, height: size.height)
                }
                if visual.overlay == .repThresholds, let overlay {
                    RepThresholdOverlayView(thresholds: thresholds, imageSize: overlay.imageSize)
                        .frame(width: size.width, height: size.height)
                }

                if let overlay, visual.showsLiveSkeleton {
                    WorkoutJointOverlayView(overlay: overlay, visualState: visual)
                        .frame(width: size.width, height: size.height)
                        .opacity(visual.primary == .lost ? 0.2 : 1)
                    if holdProgress() != nil {
                        HoldProgressRingView(overlay: overlay, progress: holdProgress)
                            .frame(width: size.width, height: size.height)
                    }
                }
        }
    }
}

/// How the stage's contents are sized from the picture's shape. Pure, so every case is tested with literal numbers.
enum WorkoutStageFill {
    /// The size of the frame that holds the preview and the overlays, centred in the stage and clipped to it.
    /// - A tall or wide picture covers the stage.
    /// - A standard picture stays fitted as today (the stage itself, which the preview and overlays aspect-fit), except in
    ///   a `.tall` window, where it grows to cover half of the height the fit leaves empty.
    static func contentSize(picture: CameraPictureShape, aspect: CGFloat, stage: CGSize, window: WindowShape) -> CGSize {
        guard stage.width > 0, stage.height > 0, aspect > 0 else { return stage }
        switch picture {
        case .tall, .wide:
            let width = max(stage.width, stage.height * aspect)
            return CGSize(width: width, height: width / aspect)
        case .standard:
            guard case .tall = window else { return stage }
            let fitHeight = min(stage.height, stage.width / aspect)
            guard fitHeight < stage.height else { return stage }
            let height = fitHeight + (stage.height - fitHeight) / 2
            return CGSize(width: height * aspect, height: height)
        }
    }
}

/// Hands its content the picture the camera is giving, once capture has applied it and the old overlays are gone.
struct AppliedCameraPicture<Content: View>: View {
    let session: AVCaptureSession?
    @ViewBuilder let content: (CameraPictureShape, CGFloat) -> Content
    @State private var applied = AppliedCameraRotation(angle: CameraRotation.ordinaryAngle, revision: 0)
    @Environment(\.windowShape) private var windowShape

    var body: some View {
        content(applied.picture, CameraCapturePlan.aspectRatio(of: applied.picture, angle: applied.angle))
            .onAppear {
                CameraRotationState.shared.setPicture(windowShape.cameraPicture)
                read()
            }
            // The wish changes with the window; what the stage shows changes only when capture has applied it.
            .onChange(of: windowShape.cameraPicture) { _, wanted in CameraRotationState.shared.setPicture(wanted) }
            .onDisappear { CameraRotationState.shared.setPicture(.standard) }
            .onChange(of: session) { _, _ in read() }
            .onReceive(NotificationCenter.default.publisher(for: CameraRotationState.acknowledgedDidChange)) { _ in read() }
            .onReceive(NotificationCenter.default.publisher(for: CameraRotationState.appliedDidChange)) { _ in
                // The capture queue's turn comes first; the preview acknowledges it later, which posts again.
                DispatchQueue.main.async { read() }
            }
    }

    private func read() {
        guard let session, let shown = CameraRotationState.shared.acknowledged(for: session) else { return }
        if shown != applied { applied = shown }
    }
}
