import FluidAudio
import Foundation

/// Kokoro 82M (hexgrad, Apache 2.0), as Heart. Before iOS 27, Core ML can
/// crash while running it, and takes the app along.
@available(iOS 27.0, *)
struct Kokoro: SpeechSynthesis {
    /// FluidAudio pins the model's files itself.
    static let folder = ModelFolder(name: "kokoro", version: "v3")

    private let manager: KokoroAneManager

    /// The smallest of its setups, 149 MB, and one without the GPU.
    /// It doesn't report progress.
    static func load(onProgress _: @escaping @Sendable (Double) -> Void) async throws -> Kokoro {
        let manager = KokoroAneManager(
            defaultVoice: "af_heart",
            directory: folder.url,
            computeUnits: .aneTailCpu,
            version: .v3,
            foldedGenerator: false
        )
        try await manager.initialize()
        return Kokoro(manager: manager)
    }

    func samples(for text: String) async throws -> [Float] {
        try await manager.synthesizeDetailed(text: text).samples
    }
}
