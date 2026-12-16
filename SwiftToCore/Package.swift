// swift-tools-version: 5.7
import PackageDescription

let package = Package(
    name: "SwiftToCore",
    platforms: [.iOS(.v16)],
    products: [.library(name: "SwiftToCore", targets: ["SwiftToCore"])],
    targets: [
        .binaryTarget(
            name: "SwiftToTorrent",
            url: "https://github.com/vuca739/swiftto/releases/download/torrent-engine-build-12/SwiftToTorrent.xcframework.zip",
            checksum: "0402a5dc8f43e4cee5b571de9ec75e31047ff070b8892634abc637e035fe2785"
        ),
        .target(
            name: "SwiftToCore",
            dependencies: [
                .target(name: "SwiftToTorrent", condition: .when(platforms: [.iOS]))
            ],
            path: "Sources/SwiftToCore"
        ),
        .testTarget(
            name: "SwiftToCoreTests",
            dependencies: ["SwiftToCore"],
            path: "Tests/SwiftToCoreTests"
        )
    ]
)
