// swift-tools-version: 5.7
import PackageDescription

let package = Package(
    name: "SwiftToCore",
    platforms: [.iOS(.v16)],
    products: [.library(name: "SwiftToCore", targets: ["SwiftToCore"])],
    targets: [
        .target(name: "SwiftToCore", path: "Sources/SwiftToCore"),
        .testTarget(
            name: "SwiftToCoreTests",
            dependencies: ["SwiftToCore"],
            path: "Tests/SwiftToCoreTests"
        )
    ]
)
