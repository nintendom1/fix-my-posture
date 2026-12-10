import CoreGraphics
import Foundation

extension ExerciseID {
    static let pushUp = ExerciseID(rawValue: "push_up")
}

extension CoachingCueID {
    static let pushUpLower = CoachingCueID(rawValue: "pushup.lower")
    static let pushUpFullExtension = CoachingCueID(rawValue: "pushup.full_extension")
    static let pushUpControlledLowering = CoachingCueID(rawValue: "pushup.controlled_lowering")
    /// Side-on only: the floor view looks along the body, so it can't see the hips sag or pike.
    static let pushUpBodyLine = CoachingCueID(rawValue: "pushup.body_line")
}

/// Prototype thresholds for push-ups filmed by a phone on the floor facing the head. Heuristics to tune
/// on device.
///
/// - Signal `h` is how far the shoulders sit above the planted hands, in arm lengths (upper arm + forearm),
///   averaged over both arms. The arms stand roughly upright in the image, so the longest recent arm length
///   (locked at the top) is a full ruler at any distance. Arms straight reads about 1; at the bottom the
///   shoulders sink toward the hands.
/// - The 2D elbow angle pairs with `h`, so leaning without bending the arms isn't counted.
struct PushUpConfiguration: Codable {
    /// Up (the start): arms nearly straight, shoulders well above the hands.
    var upMinRatio: Double = 0.8
    var upMinElbowAngle: Double = 150
    /// Down (the counted end): shoulders low, elbows bent.
    var downMaxRatio: Double = 0.5
    var downMaxElbowAngle: Double = 110
    var confirmationSamples = 2
    var minimumRepDuration: TimeInterval = 0.8
    var maximumSampleGap: TimeInterval = 0.28
    /// A longer gap is allowed only between two deep samples with planted wrists and a stable ruler.
    var maximumBottomGap: TimeInterval = 0.8
    /// Allowed wrist movement during a bottom dropout, as a fraction of the last arm ruler.
    var maximumBottomWristShift: CGFloat = 0.15
    /// Allowed ruler change during a bottom dropout, as a fraction of the last measured ruler.
    var maximumBottomRulerChange: Double = 0.2
    var minimumJointConfidence: Double = 0.4
    /// Face down at the bottom, Vision loses the face and the shoulders fall to about 0.3-0.37 confidence while the
    /// elbows and wrists stay at 0.7 or more (local recordings). Down to this floor, a shoulder still counts while
    /// both elbows and both wrists reach `supportingArmConfidence` and it stays continuous with the last confident
    /// shoulder (see `SupportedShoulders`). Counting and framing use the same rule.
    var supportedShoulderConfidence: Double = 0.3
    var supportingArmConfidence: Double = 0.6
    /// Sideways room for a supported shoulder, in arm lengths. The recorded face-down bottom sat within 0.16.
    var maximumSupportedShoulderDrift: CGFloat = 0.3
    var rulerWindow = 10
    var wristSmoothing: CGFloat = 0.4
    var referenceTimeout: TimeInterval = 6

    // Form coaching. The guide's own demonstration raises none of these.

    var attemptMinimumDrop: Double = 0.2
    /// "Push all the way up": after the bottom, rose this far and went down again without straightening.
    var returnRise: Double = 0.2
    /// "Lower with control": the shoulders took less than this from the Up line to the Down line. The demo's
    /// 1.5 s lowering reads 0.43 s; 0.2 s is a lowering faster than about 0.7 s.
    var minimumDescentTime: TimeInterval = 0.2

    static let standard = PushUpConfiguration()

    /// Arms as straight as Up set the ceiling, and the last confident shoulder is kept as long as the analyzer bridges
    /// a bottom dropout. A floor at or above `minimumJointConfidence` leaves nothing to support, so there's no rule.
    var supportedShoulders: SupportedShoulderRule? {
        guard supportedShoulderConfidence < minimumJointConfidence else { return nil }
        return SupportedShoulderRule(minimumConfidence: supportedShoulderConfidence,
                                     armConfidence: supportingArmConfidence,
                                     maximumDrift: maximumSupportedShoulderDrift, straightElbowAngle: upMinElbowAngle,
                                     maximumGap: maximumBottomGap)
    }
}

/// The push-up has two camera views: the usual floor view, with the phone in front looking up at the head, and a
/// side-on view with the phone beside the user. Nobody turns around mid-set in a plank, so the view is chosen
/// during setup only.
enum PushUpExercise {
    static func definition(configuration: PushUpConfiguration = .standard,
                           view: ExerciseCameraView = .floor,
                           sideConfiguration: PlantedPushUpConfiguration = .floor) -> ExerciseDefinition {
        var definition = view == .side
            ? sideDefinition(configuration: configuration, sideConfiguration: sideConfiguration)
            : floorDefinition(configuration: configuration, sideConfiguration: sideConfiguration)
        definition.choosesViewAtSetup = true
        return definition
    }

    private static var presentation: ExercisePresentation {
        ExercisePresentation(
            shortName: "Push-Up",
            muscles: ["Chest", "Triceps"],
            filterGroups: [.upper, .bodyweight],
            gradient: ExerciseGradient(token: .pushup, stops: ["#22c38e", "#7be0b4"], angle: 135),
            symbolName: "figure.strengthtraining.traditional",
            equipmentLine: "Bodyweight",
            cameraSetupLine: "Phone on the floor, in front or beside you",
            watchesFor: [
                WatchItem(cueID: .pushUpLower, text: "Lowering far enough"),
                WatchItem(cueID: .pushUpFullExtension, text: "Pressing to straight arms")
            ]
        )
    }

    private static let voiceAliases = ["push ups", "pushups", "push up", "press ups"]

    private static var reminders: [CoachingCue] {
        [
            .reminder(CoachingCueID(rawValue: "pushup.reminder.brace"), "Brace your core."),
            .reminder(CoachingCueID(rawValue: "pushup.reminder.hands"), "Hands under your shoulders."),
            .reminder(CoachingCueID(rawValue: "pushup.reminder.breathe"), "Breathe out as you push.")
        ]
    }

    private static func floorDefinition(configuration: PushUpConfiguration,
                                        sideConfiguration: PlantedPushUpConfiguration) -> ExerciseDefinition {
        ExerciseDefinition(
            id: .pushUp,
            displayName: "Push-Up",
            presentation: presentation,
            spokenName: "push-up",
            sets: 2,
            targetReps: 10...10,
            autoCompleteReps: 10,
            targetRangeAnnouncementReps: nil,
            restSeconds: 60,
            requiredJoints: [.leftShoulder, .rightShoulder, .leftElbow, .rightElbow, .leftWrist, .rightWrist],
            focusSegments: [
                FocusSegment(from: .leftShoulder, to: .leftElbow, style: .limb),
                FocusSegment(from: .leftElbow, to: .leftWrist, style: .limb),
                FocusSegment(from: .rightShoulder, to: .rightElbow, style: .limb),
                FocusSegment(from: .rightElbow, to: .rightWrist, style: .limb),
                FocusSegment(from: .leftShoulder, to: .rightShoulder, style: .reference)
            ],
            headroomArmLengths: nil,
            // Local recordings, as medians of shoulder span / image width and lower wrist y / image height (from the
            // top, unmirrored portrait pixels). A far setup that tracked through the set measured 0.19 and 0.56.
            // Too-close setups measured 0.25-0.30 with wrists at 0.71-0.73 at Ready (the body or face was lost on
            // most reps), and 0.29-0.32 with wrists at 0.58 mid-set. Seen from the floor, the span is narrower at
            // Down than at Up (0.17 vs 0.19 far, 0.21 vs 0.25 close), so it is widest in the Ready plank. These
            // limit passes the far setup with margin and holds every close one; it clears 0.02 below, at 0.21.
            // No wrist-height limit: on device the hands stayed 0.72-0.78 down the frame at every distance (it
            // follows the phone's tilt, not its distance), so "move the phone farther" could never clear it, and
            // the span alone already holds every too-close setup above.
            maximumShoulderSpan: 0.23,
            supportedShoulders: configuration.supportedShoulders,
            framingUnreliableAfter: configuration.maximumBottomGap,
            countsArmsIndependently: false,
            setupLine: "Lay the phone on the floor a long step in front of your hands, tilted up to see you, and get into a plank facing it.",
            voiceAliases: voiceAliases,
            guide: guide,
            coachingCues: [
                .corrective(.pushUpLower, "Go a little lower.", trigger: .perRep, priority: 50,
                            joints: [.leftShoulder, .rightShoulder, .leftElbow, .rightElbow]),
                .corrective(.pushUpFullExtension, "Push all the way up.", trigger: .perRep, priority: 40,
                            joints: [.leftElbow, .rightElbow, .leftWrist, .rightWrist]),
                .corrective(.pushUpControlledLowering, "Lower with control.", trigger: .perRep, priority: 30,
                            joints: [.leftShoulder, .rightShoulder, .leftElbow, .rightElbow])
            ],
            reminders: reminders,
            // Around the shoulders: the head above, the hands below, and the elbows flaring out.
            motionEnvelope: MotionEnvelope(above: 0.5, below: 1.1, outward: 0.6),
            cameraView: .floor,
            warnsAboutTilt: false,
            equipment: .bodyweight,
            plantedJoints: [.leftWrist, .rightWrist],
            makeAnalyzer: { epoch in PushUpAnalyzer(epoch: epoch, configuration: configuration) },
            diagnostics: ExerciseDiagnostics(configuration) { recorded in
                definition(configuration: recorded, view: .floor, sideConfiguration: sideConfiguration)
            },
            views: [.floor, .side],
            buildView: { definition(configuration: configuration, view: $0, sideConfiguration: sideConfiguration) }
        )
    }

    /// Side-on, the push-up is a planted-hands push-up on the floor: the arm nearer the phone is counted.
    private static func sideDefinition(configuration: PushUpConfiguration,
                                       sideConfiguration: PlantedPushUpConfiguration) -> ExerciseDefinition {
        let arms: Set<LandmarkType> = [.leftShoulder, .leftElbow, .leftWrist, .rightShoulder, .rightElbow, .rightWrist]
        return ExerciseDefinition(
            id: .pushUp,
            displayName: "Push-Up",
            presentation: presentation,
            spokenName: "push-up",
            sets: 2,
            targetReps: 10...10,
            autoCompleteReps: 10,
            targetRangeAnnouncementReps: nil,
            restSeconds: 60,
            requiredJoints: [],
            focusSegments: [
                FocusSegment(from: .leftShoulder, to: .leftElbow, style: .limb),
                FocusSegment(from: .leftElbow, to: .leftWrist, style: .limb),
                FocusSegment(from: .rightShoulder, to: .rightElbow, style: .limb),
                FocusSegment(from: .rightElbow, to: .rightWrist, style: .limb),
                FocusSegment(from: .leftShoulder, to: .leftHip, style: .reference),
                FocusSegment(from: .leftHip, to: .leftKnee, style: .reference),
                FocusSegment(from: .leftKnee, to: .leftAnkle, style: .reference),
                FocusSegment(from: .rightShoulder, to: .rightHip, style: .reference),
                FocusSegment(from: .rightHip, to: .rightKnee, style: .reference),
                FocusSegment(from: .rightKnee, to: .rightAnkle, style: .reference)
            ],
            headroomArmLengths: nil,
            centersInFrame: false,
            countsArmsIndependently: false,
            setupLine: "Put the phone on the floor beside you, standing upright, a few steps away, and get into a plank side-on to it.",
            voiceAliases: voiceAliases,
            guide: sideGuide,
            coachingCues: [
                .corrective(.pushUpLower, "Go a little lower.", trigger: .perRep, priority: 50, joints: arms),
                .corrective(.pushUpFullExtension, "Push all the way up.", trigger: .perRep, priority: 40, joints: arms),
                .corrective(.pushUpBodyLine, "Keep your body in a straight line.", trigger: .perRep, priority: 35,
                            joints: [.leftShoulder, .leftHip, .leftAnkle, .rightShoulder, .rightHip, .rightAnkle])
            ],
            reminders: reminders,
            motionEnvelope: MotionEnvelope(above: 0.3, below: 0.9, outward: 1.0),
            cameraView: .side,
            anyOfRequiredJoints: [
                [.leftShoulder, .leftElbow, .leftWrist],
                [.rightShoulder, .rightElbow, .rightWrist]
            ],
            equipment: .bodyweight,
            plantedJoints: [.leftWrist, .rightWrist],
            makeAnalyzer: { epoch in PlantedPushUpAnalyzer(epoch: epoch, configuration: sideConfiguration) },
            diagnostics: ExerciseDiagnostics(sideConfiguration) { recorded in
                definition(configuration: configuration, view: .side, sideConfiguration: recorded)
            },
            views: [.floor, .side],
            buildView: { definition(configuration: configuration, view: $0, sideConfiguration: sideConfiguration) }
        )
    }

    private static var sideGuide: ExerciseGuide {
        // Straight arms stand under the shoulders. At the bottom the elbows point back toward the feet, an 80° bend.
        let up = ArmAngles(upperArmElevation: -90, forearmElevation: -90)
        let down = ArmAngles(upperArmElevation: -155, forearmElevation: -55)
        return ExerciseGuide(
            summary: "2 sets × 10 reps · No equipment · Side camera on the floor",
            steps: [
                GuideStep(title: "Start", detail: "Put the phone on the floor beside you, standing upright, a few steps away. Get into a plank side-on to it, hands under your shoulders and arms straight."),
                GuideStep(title: "Lower", detail: "Bend your elbows to lower your chest toward the floor, keeping your body in a straight line."),
                GuideStep(title: "Push", detail: "Push back up until your arms are straight. That's one rep.")
            ],
            tip: "Keep your whole body in view, from your head to your feet.",
            walkthrough: "This is the push-up, side-on. Put the phone on the floor beside you, standing upright, a few steps away. "
                + "Get into a plank side-on to it, with your hands under your shoulders and your arms straight. "
                + "Bend your elbows to lower your chest toward the floor, keeping your body in a straight line. "
                + "Then push back up until your arms are straight. That's one rep.",
            startPositionInstruction: "Hold a plank with straight arms",
            motion: ArmMotion(keyframes: [
                ArmKeyframe(angles: up, moveDuration: 0, holdDuration: 1.0, stepIndex: 0),
                ArmKeyframe(angles: down, moveDuration: 1.5, holdDuration: 0.3, stepIndex: 1),
                ArmKeyframe(angles: up, moveDuration: 1.0, holdDuration: 0, stepIndex: 2)
            ], holdsDumbbells: false, floorPushUp: true)
        )
    }

    private static var guide: ExerciseGuide {
        // Seen from the floor: arms straight under the shoulders, then elbows bend out and the shoulders sink.
        let up = ArmAngles(upperArmElevation: -90, forearmElevation: -90)
        let down = ArmAngles(upperArmElevation: -25, forearmElevation: -155)
        return ExerciseGuide(
            summary: "2 sets × 10 reps · No equipment · Phone on the floor",
            steps: [
                GuideStep(title: "Start", detail: "Lay the phone on the floor a long step in front of your hands, tilted up to see you. Get into a plank facing it, hands under your shoulders and arms straight."),
                GuideStep(title: "Lower", detail: "Bend your elbows to lower your chest toward the floor, keeping your body in a straight line."),
                GuideStep(title: "Push", detail: "Push back up until your arms are straight. That's one rep.")
            ],
            tip: "Prop the phone against something so it leans back a little; the tilt warning stays off for push-ups.",
            walkthrough: "This is the push-up. Lay the phone on the floor a long step in front of your hands, tilted up to see you. "
                + "Get into a plank facing the phone, with your hands under your shoulders and your arms straight. "
                + "Bend your elbows to lower your chest toward the floor, keeping your body in a straight line. "
                + "Then push back up until your arms are straight. That's one rep.",
            startPositionInstruction: "Hold a plank with straight arms",
            motion: ArmMotion(keyframes: [
                ArmKeyframe(angles: up, moveDuration: 0, holdDuration: 1.0, stepIndex: 0),
                ArmKeyframe(angles: down, moveDuration: 1.5, holdDuration: 0.3, stepIndex: 1),
                ArmKeyframe(angles: up, moveDuration: 1.0, holdDuration: 0, stepIndex: 2)
            ], holdsDumbbells: false)
        )
    }
}
