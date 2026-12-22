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
    @ViewBuilder let preview: () -> Preview

    var body: some View {
        GeometryReader { geo in
            ZStack {
                preview()

                if visual.overlay == .ghostDemo, let exercise {
                    WorkoutGhostOverlayView(liveOverlay: overlay,
                                            fitOverlay: ghostFitOverlay,
                                            metrics: guideMetrics,
                                            motion: exercise.guide.motion,
                                            cameraView: exercise.cameraView)
                        .id(exercise.id)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
                if visual.overlay == .repThresholds, let overlay {
                    RepThresholdOverlayView(thresholds: thresholds, imageSize: overlay.imageSize)
                        .frame(width: geo.size.width, height: geo.size.height)
                }

                if let overlay, visual.showsLiveSkeleton {
                    WorkoutJointOverlayView(overlay: overlay, visualState: visual)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .opacity(visual.primary == .lost ? 0.2 : 1)
                    if holdProgress() != nil {
                        HoldProgressRingView(overlay: overlay, progress: holdProgress)
                            .frame(width: geo.size.width, height: geo.size.height)
                    }
                }

                WorkoutTipOverlayView(tip: tip,
                                      protectedRects: tipProtectedRects(geo.size),
                                      hudRects: hudRects,
                                      borderTint: visual.primary == .tip ? CameraGlass.warning : nil)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}
