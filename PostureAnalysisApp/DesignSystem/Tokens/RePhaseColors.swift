import SwiftUI

/// The Re:Phase colour vocabulary, copied from `Design/RePhase/rephase_cinematic_motion.html`.
/// Raw hex values live here so tests can compute contrast without touching SwiftUI.
enum RePhaseColors {
    enum Hex {
        static let porcelain: UInt32 = 0xF4F6F8
        static let memoryGlass: UInt32 = 0xD7E0E9
        static let sentimentalBlue: UInt32 = 0x9DB5D0
        static let mint: UInt32 = 0xA5D9C5
        static let warmDaylight: UInt32 = 0xF3E3C9
        static let deepSlate: UInt32 = 0x34465C
        static let ink: UInt32 = 0x26394D
        static let mutedInk: UInt32 = 0x526C7E
        static let buttonStart: UInt32 = 0x385674
        static let buttonEnd: UInt32 = 0x526E8A
        static let startButtonStart: UInt32 = 0xD2EBDF
        static let startButtonEnd: UInt32 = 0xA4D9C7
        static let heroStart: UInt32 = 0x9EB7C9
        static let heroMiddle: UInt32 = 0xD4E0E7
        static let heroEnd: UInt32 = 0xF5EBD9
        static let ambientStart: UInt32 = 0xD6E4EE
        static let ambientMiddle: UInt32 = 0xF9FBFA
        static let ambientEnd: UInt32 = 0xE3EEE8
        static let navSelected: UInt32 = 0x315C68
        /// The prototype's panel accent bar (`.panel:before`).
        static let panelAccent: UInt32 = 0x73A797
    }

    static let porcelain = Color(hex: Hex.porcelain)
    static let memoryGlass = Color(hex: Hex.memoryGlass)
    static let sentimentalBlue = Color(hex: Hex.sentimentalBlue)
    static let mint = Color(hex: Hex.mint)
    static let warmDaylight = Color(hex: Hex.warmDaylight)
    static let deepSlate = Color(hex: Hex.deepSlate)
    static let ink = Color(hex: Hex.ink)
    static let mutedInk = Color(hex: Hex.mutedInk)
    static let buttonStart = Color(hex: Hex.buttonStart)
    static let buttonEnd = Color(hex: Hex.buttonEnd)
    static let navSelected = Color(hex: Hex.navSelected)
    static let panelAccent = Color(hex: Hex.panelAccent)

    /// Primary button fill, buttonStart to buttonEnd.
    static let buttonGradient = LinearGradient(
        colors: [buttonStart, buttonEnd],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Start button fill, a soft mint.
    static let startButtonGradient = LinearGradient(
        colors: [Color(hex: Hex.startButtonStart), Color(hex: Hex.startButtonEnd)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Hero gradient, CSS 120deg.
    static let heroGradient = LinearGradient(
        colors: [Color(hex: Hex.heroStart), Color(hex: Hex.heroMiddle), Color(hex: Hex.heroEnd)],
        startPoint: UnitPoint(x: 0.067, y: 0.25),
        endPoint: UnitPoint(x: 0.933, y: 0.75)
    )

    /// Ambient background gradient, CSS 135deg.
    static let ambientGradient = LinearGradient(
        colors: [Color(hex: Hex.ambientStart), Color(hex: Hex.ambientMiddle), Color(hex: Hex.ambientEnd)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// The palette `ColorTokens.palette(for: .light)` returns.
    static let lightPalette = ColorPalette(
        brand: buttonStart,
        accent: mint,
        success: Color(hex: 0x2F7D62),
        warning: Color(hex: 0x8A5A12),
        danger: Color(hex: 0xA13A4A),
        restInfo: sentimentalBlue,
        backgroundPrimary: porcelain,
        backgroundCard: Color(hex: 0xFFFFFF, alpha: 0.75),
        borderCard: Color(hex: 0xFFFFFF),
        textPrimary: ink,
        textSecondary: deepSlate,
        textMuted: mutedInk,
        textSubtle: mutedInk,
        tabActive: navSelected,
        tabPostureActive: buttonStart,
        tabInactive: mutedInk,
        hudToggleOff: Color(hex: 0xA13A4A, alpha: 0.7),
        filterSelectedText: ink,
        filterUnselectedBackground: memoryGlass,
        filterUnselectedText: ink
    )
}
