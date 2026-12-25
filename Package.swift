// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Nudge",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "NudgeCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "Nudge", dependencies: ["NudgeCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "NudgeCoreTests", dependencies: ["NudgeCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
