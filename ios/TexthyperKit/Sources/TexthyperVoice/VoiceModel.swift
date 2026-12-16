import Foundation

/// A text-to-speech model, loaded, that reads English in one voice. Models
/// have to run on the Neural Engine and the CPU alone: iOS doesn't let an app
/// use the GPU with the screen locked.
protocol SpeechSynthesis: Sendable {
    static var folder: ModelFolder { get }

    /// Loads the model, downloading what isn't on the device yet.
    static func load(onProgress: @escaping @Sendable (Double) -> Void) async throws -> Self
    func samples(for text: String) async throws -> [Float]
}

/// A model to download, which is in memory only while it's in use.
public actor VoiceModel {
    public static let sampleRate = 24_000.0

    public static let phonon = VoiceModel(Phonon.self)
    @available(iOS 27.0, *)
    public static let kokoro = VoiceModel(Kokoro.self)

    struct NotInstalled: Error {}

    private let synthesis: any SpeechSynthesis.Type
    private var loaded: Task<any SpeechSynthesis, any Error>?

    init(_ synthesis: any SpeechSynthesis.Type) {
        self.synthesis = synthesis
    }

    public nonisolated var isInstalled: Bool {
        synthesis.folder.isInstalled
    }

    /// Downloads the model and speaks once: iOS compiles it for the device's
    /// Neural Engine the first time, which is better waited for here than at
    /// the first article. It starts from nothing, because a download cut
    /// short can look complete.
    public func install(onProgress: @escaping @Sendable (Double) -> Void) async throws {
        do {
            try synthesis.folder.create()
            _ = try await synthesis.load(onProgress: onProgress).samples(for: "Hello.")
            try Task.checkCancellation()
            try synthesis.folder.markInstalled()
        } catch {
            try? synthesis.folder.remove()
            throw error
        }
    }

    public func remove() throws {
        unload()
        try synthesis.folder.remove()
    }

    /// Frees the model's memory; the next text loads it again.
    public func unload() {
        loaded = nil
    }

    /// Mono, at `sampleRate`.
    public func samples(for text: String) async throws -> [Float] {
        // Loading what was removed would download it again.
        guard isInstalled else { throw NotInstalled() }
        let loaded = loaded ?? Task { [synthesis] in try await synthesis.load { _ in } }
        self.loaded = loaded
        let model: any SpeechSynthesis
        do {
            model = try await loaded.value
        } catch {
            self.loaded = nil
            throw error
        }
        return try await model.samples(for: text)
    }
}

/// Where a model's files are, in Application Support and out of backups.
struct ModelFolder {
    private static let root = URL.applicationSupportDirectory.appending(path: "Voices", directoryHint: .isDirectory)

    private let model: URL
    let url: URL

    /// A model with a new version is downloaded again.
    init(name: String, version: String) {
        model = Self.root.appending(path: name, directoryHint: .isDirectory)
        url = model.appending(path: version, directoryHint: .isDirectory)
    }

    /// Written once the model has been downloaded and has spoken.
    private var marker: URL {
        url.appending(path: "installed")
    }

    var isInstalled: Bool {
        FileManager.default.fileExists(atPath: marker.path)
    }

    func create() throws {
        try remove()
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var root = Self.root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try root.setResourceValues(values)
    }

    func markInstalled() throws {
        try Data().write(to: marker)
    }

    func remove() throws {
        guard FileManager.default.fileExists(atPath: model.path) else { return }
        try FileManager.default.removeItem(at: model)
    }
}
