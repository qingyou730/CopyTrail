// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "CopyTrail",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "CopyTrail", targets: ["CopyTrail"])
    ],
    targets: [
        .executableTarget(
            name: "CopyTrail",
            path: "Sources"
        )
    ]
)
