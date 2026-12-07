// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TexthyperKit",
    defaultLocalization: "en",
    platforms: [.iOS("26.0")],
    products: [
        .library(name: "TexthyperKit", targets: ["TexthyperKit"]),
    ],
    targets: [
        .target(
            name: "TexthyperKit",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "TexthyperKitTests",
            dependencies: ["TexthyperKit"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
