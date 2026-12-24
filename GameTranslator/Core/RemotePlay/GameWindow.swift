#if REMOTE_PLAY
import AVFoundation
import AVKit
import UIKit

/// The small window (picture in picture) that keeps the game, and so the translation, going outside the app.
protocol GameWindowing: AnyObject {
    /// Works on this device.
    var isSupported: Bool { get }
    /// The user closed the window while in another app: nothing keeps the app running after this.
    var onClose: (() -> Void)? { get set }
    /// From now on, leaving the app opens the window by itself.
    func prepare()
    func open()
    /// Back in the app: the full picture takes over again.
    func close()
    /// The game ended.
    func finish()
}

/// `AVPictureInPictureController` over the layer the game is already drawn in.
/// The system keeps an app with an open window running, which is what keeps the TV's subtitles coming.
final class SystemGameWindow: NSObject, GameWindowing {
    var onClose: (() -> Void)?

    private let layer: AVSampleBufferDisplayLayer
    private var controller: AVPictureInPictureController?
    /// Set when the window closes because the user tapped it to come back.
    private var isReturning = false

    init(layer: AVSampleBufferDisplayLayer) {
        self.layer = layer
    }

    var isSupported: Bool { AVPictureInPictureController.isPictureInPictureSupported() }

    func prepare() {
        guard isSupported, controller == nil else { return }
        // The system only allows the window with a playback session. The game has no sound here,
        // so it is mixed: the user's music and calls go on.
        let audio = AVAudioSession.sharedInstance()
        try? audio.setCategory(.playback, mode: .moviePlayback, options: .mixWithOthers)
        try? audio.setActive(true)
        let controller = AVPictureInPictureController(
            contentSource: .init(sampleBufferDisplayLayer: layer, playbackDelegate: self)
        )
        controller.delegate = self
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        // A live game cannot be skipped forward or back.
        controller.requiresLinearPlayback = true
        self.controller = controller
    }

    func open() { controller?.startPictureInPicture() }

    func close() {
        guard let controller, controller.isPictureInPictureActive else { return }
        isReturning = true
        controller.stopPictureInPicture()
    }

    func finish() {
        guard let controller else { return }
        self.controller = nil
        isReturning = false
        controller.canStartPictureInPictureAutomaticallyFromInline = false
        controller.delegate = nil
        controller.stopPictureInPicture()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

extension SystemGameWindow: AVPictureInPictureControllerDelegate {
    func pictureInPictureController(
        _ controller: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler done: @escaping (Bool) -> Void
    ) {
        // The game screen is still there behind the window.
        isReturning = true
        done(true)
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        let closed = !isReturning && UIApplication.shared.applicationState == .background
        isReturning = false
        guard closed else { return }
        // A few more seconds to leave the console and clear the TV before iOS suspends the app.
        let application = UIApplication.shared
        var ending = UIBackgroundTaskIdentifier.invalid
        let end: @MainActor @Sendable () -> Void = {
            guard ending != .invalid else { return }
            application.endBackgroundTask(ending)
            ending = .invalid
        }
        ending = application.beginBackgroundTask(expirationHandler: end)
        onClose?()
        Task {
            try? await Task.sleep(for: .seconds(4))
            end()
        }
    }
}

/// The window always plays: the console decides what is shown.
extension SystemGameWindow: AVPictureInPictureSampleBufferPlaybackDelegate {
    func pictureInPictureController(_ controller: AVPictureInPictureController, setPlaying playing: Bool) {
        controller.invalidatePlaybackState()
    }

    /// Without an end, the system shows it as live.
    func pictureInPictureControllerTimeRangeForPlayback(_ controller: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }

    func pictureInPictureControllerIsPlaybackPaused(_ controller: AVPictureInPictureController) -> Bool { false }

    func pictureInPictureController(
        _ controller: AVPictureInPictureController, didTransitionToRenderSize size: CMVideoDimensions
    ) {}

    func pictureInPictureController(
        _ controller: AVPictureInPictureController, skipByInterval interval: CMTime, completion done: @escaping () -> Void
    ) { done() }
}
#endif
