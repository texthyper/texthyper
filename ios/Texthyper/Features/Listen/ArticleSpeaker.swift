import AVFoundation
import MediaPlayer
import NaturalLanguage
import Observation
import TexthyperKit

/// Reads an article aloud, a paragraph at a time, in the best voice the
/// device has for its language (the user's Personal Voice when they chose
/// it). It shows in Now Playing on the Lock Screen, in Control Center and in
/// CarPlay, whose buttons pause, resume and skip a paragraph back or ahead.
@MainActor
@Observable
final class ArticleSpeaker: NSObject {
    struct Item: Equatable {
        let articleID: String
        let title: String
        let site: String
        let paragraphs: [String]
        let language: String?
    }

    private(set) var item: Item?
    private(set) var paragraph = 0
    private(set) var isPlaying = false
    var rate: Rate = .normal {
        didSet {
            UserDefaults.standard.set(rate.rawValue, forKey: "listen.rate")
            if isPlaying {
                restartParagraph()
            }
        }
    }

    /// Called as reading moves on, with how far through the article it is.
    @ObservationIgnored var onProgress: ((_ articleID: String, _ fraction: Double) -> Void)?

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    /// Utterances cancelled on purpose (a skip, a new rate) still report
    /// that they finished; only the current one moves reading on.
    @ObservationIgnored private var current: AVSpeechUtterance?
    @ObservationIgnored private var voice: AVSpeechSynthesisVoice?

    enum Rate: Double, CaseIterable, Identifiable {
        case slow = 0.85, normal = 1, fast = 1.25, faster = 1.5, fastest = 1.75

        var id: Double {
            rawValue
        }

        var title: String {
            rawValue.formatted(.number.precision(.fractionLength(0 ... 2))) + "×"
        }

        var utteranceRate: Float {
            let base = AVSpeechUtteranceDefaultSpeechRate
            return min(AVSpeechUtteranceMaximumSpeechRate, base * Float(rawValue))
        }
    }

    static let usePersonalVoiceKey = "listen.personalVoice"
    /// Listen in the reader's bar, while the system voices are only good enough for a beta.
    static let enabledKey = "listen.enabled"

    override init() {
        super.init()
        synthesizer.delegate = self
        rate = Rate(rawValue: UserDefaults.standard.double(forKey: "listen.rate")) ?? .normal
        setUpRemoteCommands()
    }

    var fraction: Double {
        guard let item, !item.paragraphs.isEmpty else { return 0 }
        return Double(paragraph) / Double(item.paragraphs.count)
    }

    func isReading(_ articleID: String) -> Bool {
        item?.articleID == articleID
    }

    /// Starts reading, from about where the reader left off.
    func play(articleID: String, title: String, site: String, text: ArticleText, from fraction: Double) {
        // Speaking queues; whatever was reading (or paused) makes way.
        current = nil
        synthesizer.stopSpeaking(at: .immediate)
        let paragraphs = [title] + text.paragraphs
        let language = Self.language(of: text)
        item = Item(articleID: articleID, title: title, site: site, paragraphs: paragraphs, language: language)
        voice = Self.bestVoice(for: language)
        let start = fraction > 0.02 && fraction < 0.98 ? Int(Double(text.paragraphs.count) * fraction) + 1 : 0
        paragraph = min(start, paragraphs.count - 1)
        activateAudioSession()
        speakCurrent()
    }

    func togglePlayback() {
        isPlaying ? pause() : resume()
    }

    func pause() {
        guard item != nil else { return }
        synthesizer.pauseSpeaking(at: .word)
        isPlaying = false
        updateNowPlaying()
    }

    func resume() {
        guard item != nil else { return }
        activateAudioSession()
        if synthesizer.isPaused {
            synthesizer.continueSpeaking()
            isPlaying = true
            updateNowPlaying()
        } else {
            speakCurrent()
        }
    }

    func skip(_ delta: Int) {
        guard let item else { return }
        paragraph = min(max(0, paragraph + delta), item.paragraphs.count - 1)
        restartParagraph()
    }

    func stop() {
        current = nil
        synthesizer.stopSpeaking(at: .immediate)
        item = nil
        isPlaying = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func restartParagraph() {
        current = nil
        synthesizer.stopSpeaking(at: .immediate)
        speakCurrent()
    }

    private func speakCurrent() {
        guard let item, item.paragraphs.indices.contains(paragraph) else { return }
        let utterance = AVSpeechUtterance(string: item.paragraphs[paragraph])
        utterance.voice = voice
        utterance.rate = rate.utteranceRate
        utterance.prefersAssistiveTechnologySettings = false
        // A breath between paragraphs, a longer one after the title.
        utterance.postUtteranceDelay = paragraph == 0 ? 0.6 : 0.25
        current = utterance
        synthesizer.speak(utterance)
        isPlaying = true
        updateNowPlaying()
    }

    private func finished(_ utterance: AVSpeechUtterance) {
        guard utterance === current, let item else { return }
        onProgress?(item.articleID, Double(paragraph + 1) / Double(item.paragraphs.count))
        if paragraph + 1 < item.paragraphs.count {
            paragraph += 1
            speakCurrent()
        } else {
            stop()
        }
    }

    // MARK: Voice

    /// The article's language, when the text says clearly.
    private static func language(of text: ArticleText) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text.prefix(words: 300).string)
        return recognizer.dominantLanguage?.rawValue
    }

    /// The user's Personal Voice when they chose it and the article is in
    /// its language, else the highest quality voice for the language, in
    /// the user's own region where there is one (en-GB for a British reader).
    static func bestVoice(for language: String?) -> AVSpeechSynthesisVoice? {
        let preferred = Locale.current.language
        let code = language ?? preferred.languageCode?.identifier ?? "en"
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(code) }
        if UserDefaults.standard.bool(forKey: usePersonalVoiceKey),
           AVSpeechSynthesizer.personalVoiceAuthorizationStatus == .authorized,
           let personal = voices.first(where: { $0.voiceTraits.contains(.isPersonalVoice) })
        {
            return personal
        }
        let regional = preferred.languageCode?.identifier == code ? "\(code)-\(preferred.region?.identifier ?? "")" : nil
        return voices
            .filter { !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice) }
            .max { score($0, regional: regional) < score($1, regional: regional) }
            ?? AVSpeechSynthesisVoice(language: code)
    }

    private static func score(_ voice: AVSpeechSynthesisVoice, regional: String?) -> Int {
        let quality = switch voice.quality {
        case .premium: 30
        case .enhanced: 20
        default: 10
        }
        return quality + (voice.language == regional ? 5 : 0)
    }

    // MARK: Now Playing

    private func activateAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [])
        try? session.setActive(true)
    }

    private func updateNowPlaying() {
        guard let item else { return }
        let wordsPerSecond = 2.6 * rate.rawValue
        let words = item.paragraphs.map { $0.split(whereSeparator: \.isWhitespace).count }
        let elapsed = Double(words.prefix(paragraph).reduce(0, +)) / wordsPerSecond
        let duration = Double(words.reduce(0, +)) / wordsPerSecond
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: item.title,
            MPMediaItemPropertyArtist: item.site,
            MPMediaItemPropertyAlbumTitle: "Texthyper",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    }

    private func setUpRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.togglePlayback() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.skip(1) }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.skip(-1) }
            return .success
        }
        center.stopCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
            return .success
        }
    }
}

extension ArticleSpeaker: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        nonisolated(unsafe) let utterance = utterance
        Task { @MainActor in self.finished(utterance) }
    }
}
