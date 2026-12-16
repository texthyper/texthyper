import AVFoundation
import MediaPlayer
import NaturalLanguage
import Observation
import Sentry
import TexthyperKit

/// Reads an article aloud, a paragraph at a time, in a natural voice when
/// one is downloaded and the article is in English, else in the best voice the
/// device has for its language (the user's Personal Voice when they chose
/// it). It shows in Now Playing on the Lock Screen, in Control Center and in
/// CarPlay, whose buttons pause, resume and skip a paragraph back or ahead.
@MainActor
@Observable
final class ArticleSpeaker {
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
    /// The natural voice is loading, and nothing sounds yet.
    private(set) var isPreparing = false
    let naturalVoices = NaturalVoices()
    var rate: Rate = .normal {
        didSet {
            UserDefaults.standard.set(rate.rawValue, forKey: "listen.rate")
            engine?.setRate(rate.rawValue)
            updateNowPlaying()
        }
    }

    /// Called as reading moves on, with how far through the article it is.
    @ObservationIgnored var onProgress: ((_ articleID: String, _ fraction: Double) -> Void)?

    @ObservationIgnored private var engine: (any SpeechEngine)?
    @ObservationIgnored private var voiceInUse: NaturalVoice?
    /// Paused by a call or another app, to go on when that ends.
    @ObservationIgnored private var isInterrupted = false
    @ObservationIgnored private var audioSessionEvents: [Task<Void, Never>] = []

    enum Rate: Double, CaseIterable, Identifiable {
        case slow = 0.85, normal = 1, fast = 1.25, faster = 1.5, fastest = 1.75

        var id: Double {
            rawValue
        }

        var title: String {
            rawValue.formatted(.number.precision(.fractionLength(0 ... 2))) + "×"
        }
    }

    static let usePersonalVoiceKey = "listen.personalVoice"
    /// Listen in the reader's bar, while the system voices are only good enough for a beta.
    static let enabledKey = "listen.enabled"

    init() {
        rate = Rate(rawValue: UserDefaults.standard.double(forKey: "listen.rate")) ?? .normal
        setUpRemoteCommands()
        followAudioSession()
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
        engine?.stop()
        unloadVoice()
        let paragraphs = [title] + text.paragraphs
        let language = Self.language(of: text)
        item = Item(articleID: articleID, title: title, site: site, paragraphs: paragraphs, language: language)
        let start = fraction > 0.02 && fraction < 0.98 ? Int(Double(text.paragraphs.count) * fraction) + 1 : 0
        paragraph = min(start, paragraphs.count - 1)
        engine = naturalEngine(for: language) ?? systemEngine(for: language)
        speakFromParagraph()
    }

    func togglePlayback() {
        isPlaying ? pause() : resume()
    }

    func pause() {
        guard item != nil else { return }
        isInterrupted = false
        engine?.pause()
        isPlaying = false
        updateNowPlaying()
    }

    func resume() {
        guard item != nil else { return }
        isInterrupted = false
        activateAudioSession()
        isPlaying = true
        if let engine {
            engine.resume()
        } else {
            speakFromParagraph()
        }
        updateNowPlaying()
    }

    func skip(_ delta: Int) {
        guard let item else { return }
        paragraph = min(max(0, paragraph + delta), item.paragraphs.count - 1)
        speakFromParagraph()
    }

    func stop() {
        engine?.stop()
        engine = nil
        unloadVoice()
        item = nil
        isPlaying = false
        isPreparing = false
        isInterrupted = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func speakFromParagraph() {
        guard let item else { return }
        let engine = engine ?? systemEngine(for: item.language)
        self.engine = engine
        activateAudioSession()
        isPlaying = true
        engine.speak(item.paragraphs, from: paragraph)
        updateNowPlaying()
    }

    private func finished(_ index: Int) {
        guard let item else { return }
        onProgress?(item.articleID, Double(index + 1) / Double(item.paragraphs.count))
        if index + 1 < item.paragraphs.count {
            paragraph = index + 1
            updateNowPlaying()
        } else {
            stop()
        }
    }

    // MARK: Engines

    private func naturalEngine(for language: String?) -> (any SpeechEngine)? {
        guard !UserDefaults.standard.bool(forKey: Self.usePersonalVoiceKey),
              let voice = naturalVoices.voice(for: language) else { return nil }
        let engine = NaturalSpeech(model: voice.model, rate: rate.rawValue)
        voiceInUse = voice
        isPreparing = true
        engine.onParagraphSpoken = { [weak self] in self?.finished($0) }
        engine.onStart = { [weak self] in self?.isPreparing = false }
        // The system's voice takes over where the natural one gave up.
        engine.onFailure = { [weak self, weak engine] error in
            guard let self, let engine, self.engine === engine else { return }
            SentrySDK.capture(error: error)
            engine.stop()
            unloadVoice()
            isPreparing = false
            self.engine = nil
            if isPlaying { speakFromParagraph() }
        }
        return engine
    }

    /// Frees the model's memory.
    private func unloadVoice() {
        guard let model = voiceInUse?.model else { return }
        voiceInUse = nil
        Task { await model.unload() }
    }

    private func systemEngine(for language: String?) -> any SpeechEngine {
        isPreparing = false
        let engine = SystemSpeech(voice: Self.bestVoice(for: language), rate: rate.rawValue)
        engine.onParagraphSpoken = { [weak self] in self?.finished($0) }
        return engine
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

    /// Pauses for a call or another app's sound, and when the headphones come off.
    private func followAudioSession() {
        let center = NotificationCenter.default
        audioSessionEvents = [
            Task { [weak self] in
                let events = center.notifications(named: AVAudioSession.interruptionNotification).map { event in
                    (type: event.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt, options: event.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt)
                }
                for await event in events {
                    let options = AVAudioSession.InterruptionOptions(rawValue: event.options ?? 0)
                    self?.interruption(began: event.type == AVAudioSession.InterruptionType.began.rawValue, shouldResume: options.contains(.shouldResume))
                }
            },
            Task { [weak self] in
                let reasons = center.notifications(named: AVAudioSession.routeChangeNotification).map { event in
                    event.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                }
                for await reason in reasons where reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                    self?.pause()
                }
            },
        ]
    }

    private func interruption(began: Bool, shouldResume: Bool) {
        if began {
            guard isPlaying else { return }
            pause()
            isInterrupted = true
        } else if isInterrupted, shouldResume {
            resume()
        }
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
