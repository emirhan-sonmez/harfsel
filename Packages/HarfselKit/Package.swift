// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "HarfselKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "HarfselKit", targets: ["HarfselKit"])
    ],
    targets: [
        .target(
            name: "HarfselKit",
            resources: [.copy("Resources/words")]
        ),
        .executableTarget(
            name: "BalanceSim",
            dependencies: ["HarfselKit"]
        ),
        .testTarget(
            name: "HarfselKitTests",
            dependencies: ["HarfselKit"]
        )
    ]
)
