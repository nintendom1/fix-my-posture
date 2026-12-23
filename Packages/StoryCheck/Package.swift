// swift-tools-version: 5.10
import PackageDescription

// `make story-check`: the writer's checker and week simulator. It runs the Narrative and StoryProgress code the app
// runs; the app does not link it. Foundation only.
let package = Package(
    name: "StoryCheck",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "story-check", targets: ["story-check"])
    ],
    dependencies: [
        .package(path: "../Narrative"),
        .package(path: "../StoryProgress")
    ],
    targets: [
        .target(name: "StoryCheck", dependencies: ["Narrative", "StoryProgress"]),
        .executableTarget(name: "story-check", dependencies: ["StoryCheck"]),
        .testTarget(name: "StoryCheckTests", dependencies: ["StoryCheck", "story-check"], exclude: ["Fixtures"])
    ]
)
