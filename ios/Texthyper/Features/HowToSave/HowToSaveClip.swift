import AVKit
import SwiftUI

/// The how-to clip: loops on its own screen, and floats over other apps once
/// the reader asks for it. Never floats without that tap.
@MainActor @Observable
final class HowToSaveClip: NSObject {
    static let aspectRatio: CGFloat = 720.0 / 900.0

    /// The clip opens with how to drag it out of the way, which only matters
    /// once it floats. An app can't pick the corner it floats in.
    private static let steps = CMTime(seconds: 3, preferredTimescale: 600)

    let canFloat = AVPictureInPictureController.isPictureInPictureSupported()

    @ObservationIgnored private let player = AVQueuePlayer()
    @ObservationIgnored private var looper: AVPlayerLooper?
    @ObservationIgnored private var pictureInPicture: AVPictureInPictureController?
    @ObservationIgnored private var loopObserver: Any?
    @ObservationIgnored private var floating: Task<Void, Never>?
    @ObservationIgnored private var onFloat: (() -> Void)?
    @ObservationIgnored private var ownsAudioSession = false

    override init() {
        super.init()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
    }

    func attach(to layer: AVPlayerLayer) {
        layer.player = player
        layer.videoGravity = .resizeAspect
        guard canFloat, let controller = AVPictureInPictureController(playerLayer: layer) else { return }
        controller.delegate = self
        controller.requiresLinearPlayback = true
        pictureInPicture = controller
    }

    /// An iPhone only allows picture in picture once the app has a playback
    /// session, so it starts with the screen, not with the tap. Mixing leaves
    /// the reader's music playing. An article being read aloud already has a
    /// session, which stays as it is.
    func start(whileSpeaking: Bool) {
        if !whileSpeaking {
            ownsAudioSession = true
            try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
            try? AVAudioSession.sharedInstance().setActive(true)
        }
        if looper == nil, let url = Bundle.main.url(forResource: "how-to-save", withExtension: "mp4") {
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
            let start = NSValue(time: CMTime(value: 1, timescale: 30))
            loopObserver = player.addBoundaryTimeObserver(forTimes: [start], queue: .main) { [weak self] in
                MainActor.assumeIsolated { self?.skipDragStep() }
            }
        }
        skipDragStep()
        player.play()
    }

    /// Closing the floating clip or leaving the app pauses it.
    func resume() {
        guard looper != nil else { return }
        player.play()
    }

    private func skipDragStep() {
        guard onFloat == nil, pictureInPicture?.isPictureInPictureActive != true else { return }
        player.seek(to: Self.steps, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func stop() {
        floating?.cancel()
        onFloat = nil
        pictureInPicture?.stopPictureInPicture()
        player.pause()
        if let loopObserver {
            player.removeTimeObserver(loopObserver)
        }
        loopObserver = nil
        looper?.disableLooping()
        looper = nil
        player.removeAllItems()
        if ownsAudioSession {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        ownsAudioSession = false
    }

    /// Floats the clip, then calls `then`. Without picture in picture, when
    /// it isn't ready within two seconds, or when the clip already floats,
    /// calls it anyway.
    func float(then: @escaping () -> Void) {
        guard onFloat == nil else { return }
        guard let pictureInPicture, !pictureInPicture.isPictureInPictureActive else { return then() }
        onFloat = then
        floating = Task {
            for _ in 0 ..< 20 where !pictureInPicture.isPictureInPicturePossible {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard !Task.isCancelled else { return }
            guard pictureInPicture.isPictureInPicturePossible else { return finishFloating() }
            await player.seek(to: .zero)
            guard !Task.isCancelled else { return }
            player.play()
            pictureInPicture.startPictureInPicture()
        }
    }

    private func finishFloating() {
        onFloat?()
        onFloat = nil
    }
}

extension HowToSaveClip: @preconcurrency AVPictureInPictureControllerDelegate {
    func pictureInPictureControllerDidStartPictureInPicture(_: AVPictureInPictureController) {
        finishFloating()
    }

    func pictureInPictureController(_: AVPictureInPictureController, failedToStartPictureInPictureWithError _: any Error) {
        finishFloating()
    }

    func pictureInPictureControllerDidStopPictureInPicture(_: AVPictureInPictureController) {
        resume()
    }

    func pictureInPictureController(_: AVPictureInPictureController, restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        completionHandler(true)
    }
}

struct HowToSavePlayer: UIViewRepresentable {
    let clip: HowToSaveClip

    func makeUIView(context _: Context) -> PlayerView {
        let view = PlayerView()
        clip.attach(to: view.playerLayer)
        return view
    }

    func updateUIView(_: PlayerView, context _: Context) {}

    final class PlayerView: UIView {
        override class var layerClass: AnyClass {
            AVPlayerLayer.self
        }

        var playerLayer: AVPlayerLayer {
            layer as! AVPlayerLayer
        }
    }
}
