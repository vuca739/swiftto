// swift-tools-version: 5.7
import PackageDescription

var swiftToTargets: [Target] = []

#if os(Linux)
// Linux runs platform-independent tests without downloading or linking iOS binaries.
swiftToTargets = [
    .target(name: "SwiftToCore", path: "Sources/SwiftToCore"),
    .testTarget(
        name: "SwiftToCoreTests",
        dependencies: ["SwiftToCore"],
        path: "Tests/SwiftToCoreTests"
    )
]
#else
swiftToTargets = [
    .binaryTarget(
        name: "SwiftToRustTorrent",
        path: "Binaries/SwiftToRustTorrent.xcframework"
    ),
    .target(
        name: "SwiftToCore",
        dependencies: ["SwiftToRustTorrent"],
        path: "Sources/SwiftToCore"
    ),
    .testTarget(
        name: "SwiftToCoreTests",
        dependencies: ["SwiftToCore"],
        path: "Tests/SwiftToCoreTests"
    )
]
#endif

let package = Package(
    name: "SwiftToCore",
    platforms: [.iOS(.v16)],
    products: [.library(name: "SwiftToCore", targets: ["SwiftToCore"])],
    targets: swiftToTargets
)
