import Narrative
import SwiftUI

/// The pure staging rules the player view draws from, so tests can check them without rendering.
enum StoryStagingMath {
    /// The numbers, shared with the story editor's preview.
    private static var numbers: StoryPresentation { .shared }

    /// Where the face sits in the art, for zooming in on it (fractions of the sprite's frame).
    static var faceAnchor: UnitPoint { UnitPoint(x: numbers.sprite.faceAnchor.x, y: numbers.sprite.faceAnchor.y) }
    /// The zoom a `zoomToFace` stage reaches when its sprite scale is too small to read as a zoom.
    static var zoomToFaceMinimumScale: CGFloat { numbers.sprite.zoomToFaceMinimumScale }
    /// The sprite's tallest height as a share of the screen.
    static var spriteHeightShare: CGFloat { numbers.sprite.heightShare }
    /// How far across the stage `x = ±1` moves her, as a share of the screen width.
    static var horizontalTravelShare: CGFloat { numbers.sprite.horizontalTravelShare }
    /// How far below the top of the text area her cut bottom edge sits, so it never shows.
    static var cutOverlap: CGFloat { numbers.sprite.cutOverlap }
    /// The text box's height at the standard text size, and the most of the screen it ever takes.
    static var dialogueBaseHeight: CGFloat { numbers.dialogue.baseHeight }
    static var dialogueMaximumShare: CGFloat { numbers.dialogue.maximumShare }
    /// The fade with a small slide whenever she appears or disappears.
    static var presenceSeconds: Double { numbers.sprite.presenceSeconds }
    static var presenceSlide: CGFloat { numbers.sprite.presenceSlide }

    /// Space above and below the text box inside the floor it stands on.
    static var floorTopPadding: CGFloat { numbers.dialogue.floorTopPadding }
    static func floorBottomPadding(safeBottom: CGFloat) -> CGFloat {
        max(safeBottom, numbers.dialogue.floorBottomMinimum) + numbers.dialogue.floorBottomExtra
    }

    /// The text box's height: fixed for a screen and text size, so nothing moves while lines type or change.
    static func dialogueHeight(scaled: CGFloat, screenHeight: CGFloat) -> CGFloat {
        min(scaled, screenHeight * dialogueMaximumShare)
    }

    /// Where the floor under the text box begins.
    static func floorTop(screenHeight: CGFloat, safeBottom: CGFloat, dialogueHeight: CGFloat) -> CGFloat {
        screenHeight - floorBottomPadding(safeBottom: safeBottom) - dialogueHeight - floorTopPadding
    }

    /// Her frame: eyes `eyeShare` of the way from the safe top to the floor (halfway by default), bottom edge hidden
    /// below the floor's top.
    /// - Parameters:
    ///   - heightShare: the tallest she grows, as a share of the stage's height.
    ///   - headTop: when set, she grows no taller than leaves her head this far below the stage's top.
    static func spriteFrame(in size: CGSize, safeTop: CGFloat, floorTop: CGFloat, aspect: CGFloat,
                            eyeShare: CGFloat = 0.5, heightShare: CGFloat? = nil, headTop: CGFloat? = nil) -> CGRect {
        // The eyes are `faceAnchor.y` down the art, so this much of its height is between them and the bottom.
        let belowEyes = 1 - faceAnchor.y
        let centered = ((floorTop - safeTop) * (1 - eyeShare) + cutOverlap) / belowEyes
        var tallest = size.height * (heightShare ?? spriteHeightShare)
        if let headTop { tallest = min(tallest, floorTop + cutOverlap - headTop) }
        let height = max(0, min(tallest, centered))
        let width = height * aspect
        return CGRect(x: (size.width - width) / 2, y: floorTop + cutOverlap - height, width: width, height: height)
    }

    /// Whether she is on screen at all: a stage that hides her, or slides her fully out, fades her away.
    static func isPresent(_ sprite: NarrativeSprite) -> Bool { sprite.visible && sprite.y < 1 }

    /// Where the stage puts her. With Reduce Motion a slide fully out is a fade where she stands.
    static func placement(_ sprite: NarrativeSprite, reduceMotion: Bool, in size: CGSize) -> CGSize {
        var offset = offset(sprite, in: size)
        if reduceMotion, sprite.y >= 1 { offset.height = 0 }
        return offset
    }

    /// How far low a hidden sprite waits, so it slides as it fades; with Reduce Motion it only fades.
    static func presenceShift(isPresent: Bool, reduceMotion: Bool) -> CGFloat {
        isPresent || reduceMotion ? 0 : presenceSlide
    }

    /// How long the fade in or out takes: about 0.3 s, longer when the stage itself dissolves or slides longer.
    static func presenceDuration(for staging: StoryStaging, reduceMotion: Bool) -> Double {
        guard !reduceMotion else { return presenceSeconds }
        return max(presenceSeconds, staging.duration,
                   staging.effect == .dissolve ? numbers.stage.dissolveMinimumSeconds : 0)
    }

    /// How sharply the gym photo is drawn: the stage's focus, reduced by its blur (0...20; `fullyBlurredAt` or more
    /// is fully blurred). Crossfading two photos does this without blurring live.
    static func effectiveFocus(_ backdrop: NarrativeBackdrop) -> Double {
        min(max(backdrop.focus, 0), 1) * (1 - min(max(backdrop.blur / numbers.backdrop.fullyBlurredAt, 0), 1))
    }

    /// The sprite's zoom about her face. Under Reduce Motion the scale is as authored, with no forced zoom.
    static func zoom(_ sprite: NarrativeSprite, effect: NarrativeStageEffect, reduceMotion: Bool) -> CGFloat {
        let scale = CGFloat(sprite.scale)
        if effect == .zoomToFace, !reduceMotion { return max(scale, zoomToFaceMinimumScale) }
        return max(scale, 1)
    }

    /// The offset that places her: `x` across the stage, `y` lowering her toward out of view (the art ends at
    /// the waist, so she is never raised).
    static func offset(_ sprite: NarrativeSprite, in size: CGSize) -> CGSize {
        let height = size.height * spriteHeightShare
        return CGSize(
            width: CGFloat(min(max(sprite.x, -1), 1)) * size.width * horizontalTravelShare,
            height: CGFloat(min(max(sprite.y, 0), 1)) * (height + numbers.sprite.hiddenExtra)
        )
    }

    /// The shortest a queued stage stays: long enough to be drawn before the next one starts from it.
    static var minimumStageSeconds: Double { numbers.stage.minimumSeconds }

    /// How long a stage takes before the next queued one may start: as long as its animation.
    static func playSeconds(for staging: StoryStaging, reduceMotion: Bool) -> Double {
        let seconds: Double
        if reduceMotion {
            seconds = TimelineMath.reducedFadeDuration
        } else {
            switch staging.effect {
            case .dissolve: seconds = max(staging.duration, numbers.stage.dissolveMinimumSeconds)
            case .zoomToFace: seconds = max(staging.duration, numbers.stage.zoomToFaceMinimumSeconds)
            case .none, .flare, .jolt: seconds = staging.duration
            }
        }
        return max(seconds, minimumStageSeconds)
    }

    /// Takes the model's queued stages in order, applying each and waiting it out.
    @MainActor
    static func playStages(of model: StoryPlayerModel, reduceMotion: Bool,
                           sleep: (Double) async throws -> Void, apply: (StoryStaging) -> Void) async {
        while !Task.isCancelled, let step = model.takeNextStage() {
            apply(step)
            do { try await sleep(playSeconds(for: step, reduceMotion: reduceMotion)) } catch { return }
        }
    }

    /// The animation a stage plays: its own duration, longer for a dissolve or a zoom, a quick fade with Reduce Motion.
    static func animation(for staging: StoryStaging, reduceMotion: Bool, isReady: Bool) -> Animation? {
        guard isReady else { return nil }
        if reduceMotion { return .easeOut(duration: TimelineMath.reducedFadeDuration) }
        switch staging.effect {
        case .dissolve:
            return .easeInOut(duration: max(staging.duration, numbers.stage.dissolveMinimumSeconds))
        case .zoomToFace:
            return .easeInOut(duration: max(staging.duration, numbers.stage.zoomToFaceMinimumSeconds))
        case .none, .flare, .jolt:
            return staging.duration > 0 ? .easeOut(duration: staging.duration) : nil
        }
    }
}
