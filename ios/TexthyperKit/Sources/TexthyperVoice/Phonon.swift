import FluidAudio
import Foundation

/// Phonon 31m (Gradium, Apache 2.0), as Teddy, its liveliest English voice.
struct Phonon: SpeechSynthesis {
    private static let repository = "FluidInference/pocket-tts-coreml"
    /// The model's files as we tested them; its repository changes often.
    private static let revision = "c2e998e269e4d4b51f74061faddb8450cd8f9a9a"

    static let folder = ModelFolder(name: "phonon", version: revision)

    private let manager: PocketTtsSmallManager

    static func load(onProgress: @escaping @Sendable (Double) -> Void) async throws -> Phonon {
        ModelRegistry.revisionOverrides[repository] = revision
        let manager = PocketTtsSmallManager(model: .phonon31m, defaultVoice: "en_gb_Teddy")
        try await manager.initialize(directory: folder.url) { onProgress($0.fractionCompleted) }
        return Phonon(manager: manager)
    }

    func samples(for text: String) async throws -> [Float] {
        try await manager.synthesizeSamples(text: text)
    }
}
