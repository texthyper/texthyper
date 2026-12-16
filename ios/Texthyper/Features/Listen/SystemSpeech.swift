import AVFoundation

/// The device's own voices.
@MainActor
final class SystemSpeech: NSObject, SpeechEngine {
    var onParagraphSpoken: ((Int) -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private let voice: AVSpeechSynthesisVoice?
    private var rate: Double
    private var paragraphs: [String] = []
    private var index = 0
    /// Utterances cancelled on purpose (a skip, a new rate) still report
    /// that they finished; only the current one moves reading on.
    private var current: AVSpeechUtterance?
    /// What was asked for: the synthesizer pauses a moment later, at the end of a word.
    private var isPaused = false

    init(voice: AVSpeechSynthesisVoice?, rate: Double) {
        self.voice = voice
        self.rate = rate
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ paragraphs: [String], from index: Int) {
        stop()
        self.paragraphs = paragraphs
        self.index = index
        isPaused = false
        speakCurrent()
    }

    func pause() {
        isPaused = true
        synthesizer.pauseSpeaking(at: .word)
    }

    func resume() {
        isPaused = false
        if current == nil {
            speakCurrent()
        } else {
            synthesizer.continueSpeaking()
        }
    }

    func stop() {
        current = nil
        synthesizer.stopSpeaking(at: .immediate)
    }

    /// An utterance keeps the rate it started with, so a paragraph being
    /// spoken starts over.
    func setRate(_ rate: Double) {
        self.rate = rate
        stop()
        if !isPaused { speakCurrent() }
    }

    private func speakCurrent() {
        guard paragraphs.indices.contains(index) else { return }
        let utterance = AVSpeechUtterance(string: paragraphs[index])
        utterance.voice = voice
        utterance.rate = min(AVSpeechUtteranceMaximumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * Float(rate))
        utterance.prefersAssistiveTechnologySettings = false
        // A breath between paragraphs, a longer one after the title.
        utterance.postUtteranceDelay = index == 0 ? 0.6 : 0.25
        current = utterance
        synthesizer.speak(utterance)
    }

    private func finished(_ utterance: AVSpeechUtterance) {
        guard utterance === current else { return }
        let spoken = index
        index += 1
        current = nil
        if !isPaused { speakCurrent() }
        onParagraphSpoken?(spoken)
    }
}

extension SystemSpeech: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        nonisolated(unsafe) let utterance = utterance
        Task { @MainActor in self.finished(utterance) }
    }

    /// Resumed before the pause took effect.
    nonisolated func speechSynthesizer(_: AVSpeechSynthesizer, didPause _: AVSpeechUtterance) {
        Task { @MainActor in
            if !self.isPaused { self.synthesizer.continueSpeaking() }
        }
    }
}
