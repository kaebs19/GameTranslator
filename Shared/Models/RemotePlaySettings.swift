import CoreGraphics

/// Playing through the official remote-play app on this phone, with translations drawn by the TV app.
nonisolated struct RemotePlaySettings: Equatable, Sendable {
    /// The broadcast reads only this part of the game picture: where the game shows its subtitles.
    /// Normalized, top-left origin, as the picture is seen upright.
    var region = RemotePlaySettings.subtitles
    /// On when the broadcast was started for remote play: it then reads only the region and sends to the TV.
    /// Off for a game on this phone, where the whole screen goes to the transcript.
    var sendsToTV = false
    /// The user said the console and the remote-play app are set up (step 1 on the home screen).
    var isConsoleReady = false

    /// The bottom 30% of the picture, where nearly every game puts subtitles.
    static let subtitles = CGRect(x: 0.05, y: 0.68, width: 0.9, height: 0.3)

    /// Kept usable: not empty, inside the picture.
    static func clamped(_ rect: CGRect) -> CGRect {
        let width = min(max(rect.width, 0.1), 1)
        let height = min(max(rect.height, 0.05), 1)
        return CGRect(
            x: min(max(rect.minX, 0), 1 - width), y: min(max(rect.minY, 0), 1 - height), width: width, height: height
        )
    }
}
