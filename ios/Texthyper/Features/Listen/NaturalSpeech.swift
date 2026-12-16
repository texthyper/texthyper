import AVFoundation
import TexthyperKit
import TexthyperVoice

/// A downloaded voice. It synthesizes a passage at a time, staying ahead
/// of what is playing.
@MainActor
final class NaturalSpeech: SpeechEngine {
    var onParagraphSpoken: ((Int) -> Void)?
    /// The first sound is there: loading the model takes a moment.
    var onStart: (() -> Void)?
    var onFailure: ((any Error) -> Void)?

    private struct Clip {
        let buffer: AVAudioPCMBuffer
        /// The paragraph that has been spoken once this has played.
        let endsParagraph: Int?
    }

    /// How much speech to have ready. Enough to ride out a busy device,
    /// little enough not to synthesize much that a skip throws away.
    private static let secondsAhead = 45.0

    private let model: VoiceModel
    private let format = AVAudioFormat(standardFormatWithSampleRate: VoiceModel.sampleRate, channels: 1)!
    private let audio = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private var isPlaying = false
    private var clips: [Clip] = []
    private var synthesis: Task<Void, Never>?
    /// Goes up when the player is emptied: clips dropped then report that
    /// they played, too.
    private var playerRun = 0
    private var configurationChanges: Task<Void, Never>?

    init(model: VoiceModel, rate: Double) {
        self.model = model
        audio.attach(player)
        audio.attach(timePitch)
        audio.connect(player, to: timePitch, format: format)
        audio.connect(timePitch, to: audio.mainMixerNode, format: format)
        timePitch.rate = Float(rate)
        // The engine stops when the output changes, to AirPods for example.
        configurationChanges = Task { [weak self, audio] in
            for await _ in NotificationCenter.default.notifications(named: .AVAudioEngineConfigurationChange, object: audio).map({ _ in }) {
                // Removed headphones pause reading; let that come first, or
                // the article goes on out loud.
                try? await Task.sleep(for: .milliseconds(300))
                self?.playAgain()
            }
        }
    }

    isolated deinit {
        configurationChanges?.cancel()
        synthesis?.cancel()
    }

    func speak(_ paragraphs: [String], from index: Int) {
        synthesis?.cancel()
        clips = []
        emptyPlayer()
        // Running from here on, silent or not, keeps the app awake in the
        // background while the model loads.
        isPlaying = true
        guard startAudio() else { return }
        synthesis = Task { [weak self, model] in
            do {
                let start = index
                for index in paragraphs.indices.dropFirst(start) {
                    let passages = SpokenText.passages(in: paragraphs[index], soon: index < start + 2)
                    for passage in passages {
                        let samples = try await model.samples(for: passage)
                        try Task.checkCancellation()
                        self?.add(samples)
                        while let ahead = self?.secondsReady, ahead > Self.secondsAhead {
                            try await Task.sleep(for: .seconds(1))
                        }
                    }
                    // A breath between paragraphs, a longer one after the title.
                    self?.add(silence: passages.isEmpty ? 0.01 : index == 0 ? 0.6 : 0.35, endsParagraph: index)
                }
            } catch where Task.isCancelled {
            } catch {
                self?.onFailure?(error)
            }
        }
    }

    func pause() {
        isPlaying = false
        player.pause()
        audio.pause()
    }

    func resume() {
        isPlaying = true
        startAudio()
    }

    func stop() {
        synthesis?.cancel()
        isPlaying = false
        clips = []
        emptyPlayer()
        audio.stop()
    }

    func setRate(_ rate: Double) {
        timePitch.rate = Float(rate)
    }

    // MARK: Playing

    private var secondsReady: Double {
        clips.reduce(0) { $0 + Double($1.buffer.frameLength) } / format.sampleRate
    }

    private func add(_ samples: [Float]) {
        guard let buffer = buffer(frames: samples.count) else { return }
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        add(Clip(buffer: buffer, endsParagraph: nil))
        onStart?()
        onStart = nil
    }

    private func add(silence seconds: Double, endsParagraph paragraph: Int) {
        guard let buffer = buffer(frames: Int(seconds * format.sampleRate)) else { return }
        buffer.floatChannelData![0].update(repeating: 0, count: Int(buffer.frameLength))
        add(Clip(buffer: buffer, endsParagraph: paragraph))
    }

    private func buffer(frames: Int) -> AVAudioPCMBuffer? {
        guard frames > 0 else { return nil }
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))
        buffer?.frameLength = AVAudioFrameCount(frames)
        return buffer
    }

    private func add(_ clip: Clip) {
        clips.append(clip)
        schedule(clip)
    }

    private func schedule(_ clip: Clip) {
        player.scheduleBuffer(clip.buffer, completionCallbackType: .dataPlayedBack) { [weak self, playerRun] _ in
            Task { @MainActor in self?.played(in: playerRun) }
        }
    }

    private func played(in run: Int) {
        guard run == playerRun, !clips.isEmpty else { return }
        if let paragraph = clips.removeFirst().endsParagraph {
            onParagraphSpoken?(paragraph)
        }
    }

    private func emptyPlayer() {
        playerRun += 1
        player.stop()
    }

    @discardableResult
    private func startAudio() -> Bool {
        do {
            if !audio.isRunning { try audio.start() }
            player.play()
            return true
        } catch {
            onFailure?(error)
            return false
        }
    }

    /// From the start of the passage that was playing.
    private func playAgain() {
        emptyPlayer()
        clips.forEach(schedule)
        if isPlaying { startAudio() }
    }
}
