import SwiftUI

/// Top and bottom camera HUD regions which the floating coaching tip avoids.
struct WorkoutHUDRects: SwiftUI.PreferenceKey {
    static var defaultValue: [CGRect] = []

    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}
