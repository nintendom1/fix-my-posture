import Foundation

/// Credit for the gym backdrop photograph. Keep it in sync with THIRD_PARTY_NOTICES.md.
struct BackdropCredit: Identifiable {
    let id: String
    let title: String
    let photographer: String
    let source: String
    let license: String
    let sourceURL: URL
}

enum BackdropCredits {
    static let all: [BackdropCredit] = [
        BackdropCredit(
            id: "gym",
            title: "Gym Interior",
            photographer: "Max Vakhtbovych",
            source: "Pexels",
            license: "Pexels License",
            sourceURL: URL(string: "https://www.pexels.com/photo/interior-of-modern-fitness-club-with-various-machines-and-equipment-7031705/")!
        )
    ]
}
