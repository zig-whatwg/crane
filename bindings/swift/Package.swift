// swift-tools-version:6.0
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Crane",
    platforms: [
        .iOS("17.0"),
        .macOS("14.0"),
        .tvOS("17.0"),
        .watchOS("10.0")
    ],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "Crane",
            targets: ["Crane"]
        ),
    ],
    dependencies: [
        // Dependencies declare other packages that this package depends on.
    ],
    targets: [
        // System library target for the Zig-compiled C library
        .binaryTarget(name: "CCrane", path: "CCrane.xcframework"),
        // Main library target
        .target(
            name: "Crane",
            dependencies: ["CCrane"],
            path: "Sources/Crane"
        ),
        // Test target
        .testTarget(
            name: "CraneTests",
            dependencies: ["Crane"],
            path: "Tests/CraneTests"
        ),

        .executableTarget(
            name: "CraneTest",
            dependencies: [
                "Crane"
            ]
        ),
    ]
)
