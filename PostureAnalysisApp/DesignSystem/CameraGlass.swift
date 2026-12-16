import SwiftUI

/// The light glass for panels and controls over live video. Unlike `homeGlass`, the backing is nearly opaque, because
/// whatever the camera sees is behind it: text must hold its contrast over a black frame as well as a white one.
/// Raw values live here so tests can compute that contrast.
enum CameraGlass {
    /// White over the video.
    static let opacity = 0.94
    /// A card lies over other controls, so it lets almost nothing through.
    static let cardOpacity = 0.98
    /// Quiet fill of a row or small button inside a panel.
    static let rowFillOpacity = 0.07
    /// Fill of a tinted answer button, resting and preselected.
    static let choiceFillOpacity = 0.14
    static let selectedChoiceFillOpacity = 0.30

    /// Text colors that stay readable on the glass. The state colors are darker than the ones drawn on the video.
    enum Hex {
        static let ink = RePhaseColors.Hex.ink
        static let secondary = RePhaseColors.Hex.deepSlate
        static let muted = RePhaseColors.Hex.mutedInk
        static let accent = RePhaseColors.Hex.buttonStart
        static let rest = RePhaseColors.Hex.navSelected
        static let success: UInt32 = 0x1F6B52
        static let warning: UInt32 = 0x8A5A12
        static let danger: UInt32 = 0xA13A4A
    }

    static let fill = Color.white.opacity(opacity)
    static let edge = Color.white.opacity(0.85)
    static let ink = Color(hex: Hex.ink)
    static let secondary = Color(hex: Hex.secondary)
    static let muted = Color(hex: Hex.muted)
    static let accent = Color(hex: Hex.accent)
    static let success = Color(hex: Hex.success)
    static let warning = Color(hex: Hex.warning)
    static let danger = Color(hex: Hex.danger)
    static let rowFill = ink.opacity(rowFillOpacity)

    /// The workout state's color as it reads on the glass.
    static func tintHex(for state: WorkoutVisualState.Primary) -> UInt32 {
        switch state {
        case .ready, .active: return Hex.accent
        case .paused: return Hex.muted
        case .tip, .tilt: return Hex.warning
        case .rest: return Hex.rest
        case .lost: return Hex.danger
        case .complete: return Hex.success
        }
    }

    static func tint(for state: WorkoutVisualState.Primary) -> Color {
        Color(hex: tintHex(for: state))
    }
}

extension View {
    /// A light glass backing in `shape`, with a fine white edge.
    func cameraGlass<S: Shape>(in shape: S) -> some View {
        background(CameraGlass.fill, in: shape)
            .overlay(shape.stroke(CameraGlass.edge, lineWidth: 1))
    }

    /// The backing of a large card that covers other parts of the camera screen.
    func cameraCard<S: Shape>(in shape: S) -> some View {
        background(Color.white.opacity(CameraGlass.cardOpacity), in: shape)
            .overlay(shape.stroke(CameraGlass.edge, lineWidth: 1))
    }
}
