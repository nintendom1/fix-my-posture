// swift-tools-version: 5.10
import PackageDescription

// Story progress: the weekly-cycle scoring rules for the Re:Phase story. Foundation only and fully deterministic
// (the caller passes the time, calendar, and config), so the rules run and are tested on the Mac with `swift test`.
let package = Package(
    name: "StoryProgress",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "StoryProgress", targets: ["StoryProgress"])
    ],
    targets: [
        .target(name: "StoryProgress"),
        .testTarget(name: "StoryProgressTests", dependencies: ["StoryProgress"])
    ]
)
