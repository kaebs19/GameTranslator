import CoreMedia
import CoreVideo
import Foundation
import ScreenCaptureKit

/// A window another app shows, as listed by ScreenCaptureKit.
nonisolated struct GameWindow: Identifiable, Hashable, Sendable {
    let id: CGWindowID
    let title: String
    let app: String
    /// Window-list coordinates (top-left origin).
    let frame: CGRect

    var label: String { title.isEmpty ? app : "\(app) — \(title)" }
    /// Remote Play windows first: they are what this app is for.
    var isLikelyGame: Bool {
        let name = (app + " " + title).lowercased()
        return ["remote play", "chiaki", "ps remote", "playstation", "xbox", "geforce", "steam"].contains { name.contains($0) }
    }
}

/// Lists windows and streams one of them. Needs the Screen Recording permission.
nonisolated final class WindowCapture: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    enum Failure: Error { case windowGone }

    private var stream: SCStream?
    private let onFrame: @Sendable (CVPixelBuffer) -> Void
    private let onStop: @Sendable (Error?) -> Void
    private let queue: DispatchQueue

    /// - Parameter queue: Frames are delivered here, one at a time.
    init(queue: DispatchQueue, onFrame: @escaping @Sendable (CVPixelBuffer) -> Void, onStop: @escaping @Sendable (Error?) -> Void) {
        self.queue = queue
        self.onFrame = onFrame
        self.onStop = onStop
    }

    static func windows() async throws -> [GameWindow] {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        let own = Bundle.main.bundleIdentifier
        return content.windows
            .filter { $0.windowLayer == 0 && $0.frame.width > 200 && $0.frame.height > 150 }
            .filter { $0.owningApplication?.bundleIdentifier != own }
            .map { GameWindow(id: $0.windowID, title: $0.title ?? "", app: $0.owningApplication?.applicationName ?? "", frame: $0.frame) }
            .sorted { ($0.isLikelyGame ? 0 : 1, $0.label) < ($1.isLikelyGame ? 0 : 1, $1.label) }
    }

    /// About 10 frames a second is enough for subtitles; the reader skips unchanged ones anyway.
    func start(_ window: GameWindow, scale: CGFloat) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
        guard let target = content.windows.first(where: { $0.windowID == window.id }) else { throw Failure.windowGone }
        let configuration = SCStreamConfiguration()
        configuration.width = Int(target.frame.width * scale)
        configuration.height = Int(target.frame.height * scale)
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 10)
        configuration.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        configuration.showsCursor = false
        configuration.queueDepth = 3
        configuration.capturesAudio = false
        let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: target), configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await stream.startCapture()
        self.stream = stream
    }

    func stop() async {
        try? await stream?.stopCapture()
        stream = nil
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid, Self.isComplete(sampleBuffer),
              let buffer = sampleBuffer.imageBuffer else { return }
        onFrame(buffer)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) { onStop(error) }

    /// Idle frames repeat the last picture; only complete ones carry a new one.
    private static func isComplete(_ sample: CMSampleBuffer) -> Bool {
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int,
              let status = SCFrameStatus(rawValue: raw) else { return false }
        return status == .complete
    }
}
