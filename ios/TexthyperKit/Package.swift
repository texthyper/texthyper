// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TexthyperKit",
    defaultLocalization: "en",
    platforms: [.iOS("26.0")],
    products: [
        .library(name: "TexthyperKit", targets: ["TexthyperKit"]),
        // Apart from TexthyperKit, so the extensions don't link the speech engine.
        .library(name: "TexthyperVoice", targets: ["TexthyperVoice"]),
    ],
    dependencies: [
        // Exact: it loads a model pinned to one revision (VoiceModel).
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.7", traits: ["TTS"]),
    ],
    targets: [
        .target(
            name: "TexthyperKit",
            resources: [.process("Resources")]
        ),
        .target(
            name: "TexthyperVoice",
            dependencies: [.product(name: "FluidAudio", package: "FluidAudio")]
        ),
        .testTarget(
            name: "TexthyperKitTests",
            dependencies: ["TexthyperKit"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
