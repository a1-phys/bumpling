// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Bumpling",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "BumplingCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "Bumpling", dependencies: ["BumplingCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "BumplingCoreTests", dependencies: ["BumplingCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
