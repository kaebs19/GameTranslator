#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import AVFoundation
import CoreImage
import CoreMedia
import Foundation
import os

/// Shows decoded frames. `AVSampleBufferDisplayLayer` draws on its own; no copy reaches the main thread.
nonisolated final class FrameDisplay: @unchecked Sendable {
    /// Main thread only (the view puts it on screen).
    nonisolated(unsafe) let layer: AVSampleBufferDisplayLayer
    /// Its renderer takes frames from any one thread at a time.
    private let renderer: AVSampleBufferVideoRenderer
    private var format: CMVideoFormatDescription?
    /// A second picture on an AirPlay TV; set on the main thread, used on the video thread.
    private let mirrorLock = NSLock()
    private var mirror: AVSampleBufferVideoRenderer?
    /// A waiting "take a picture" request, answered with the next frame. Nothing else keeps frames.
    private let captureLock = NSLock()
    private var captureRequest: (@Sendable (CGImage?) -> Void)?

    @MainActor init() {
        let layer = AVSampleBufferDisplayLayer()
        layer.videoGravity = .resizeAspect
        layer.backgroundColor = CGColor(gray: 0, alpha: 1)
        self.layer = layer
        renderer = layer.sampleBufferRenderer
    }

    /// From chiaki's video thread, one frame at a time.
    func show(_ picture: CVPixelBuffer) {
        if format == nil || !CMVideoFormatDescriptionMatchesImageBuffer(format!, imageBuffer: picture) {
            CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: picture, formatDescriptionOut: &format)
        }
        guard let format else { return }
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        guard CMSampleBufferCreateReadyWithImageBuffer(
            allocator: nil, imageBuffer: picture, formatDescription: format, sampleTiming: &timing, sampleBufferOut: &sample
        ) == noErr, let sample else { return }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) as? [NSMutableDictionary] {
            attachments.first?[kCMSampleAttachmentKey_DisplayImmediately] = true
        }
        Self.draw(sample, on: renderer)
        if let mirror = mirrorLock.withLock({ mirror }) {
            Self.draw(sample, on: mirror)
        }
        if let done = captureLock.withLock({ () -> (@Sendable (CGImage?) -> Void)? in
            defer { captureRequest = nil }
            return captureRequest
        }) {
            let image = CIImage(cvPixelBuffer: picture)
            done(CIContext().createCGImage(image, from: image.extent))
        }
    }

    /// iOS may ask for a flush after a while in the background or a locked phone; without it the picture stays black.
    private static func draw(_ sample: CMSampleBuffer, on renderer: AVSampleBufferVideoRenderer) {
        if renderer.status == .failed || renderer.requiresFlushToResumeDecoding { renderer.flush() }
        renderer.enqueue(sample)
    }

    /// The next frame as a picture, on chiaki's video thread. A newer request replaces an older one.
    func captureNext(_ done: @escaping @Sendable (CGImage?) -> Void) {
        captureLock.withLock { captureRequest = done }
    }

    /// Fill crops the sides (or top and bottom) so the picture covers the screen; fit shows it whole.
    @MainActor func setFills(_ fills: Bool) {
        layer.videoGravity = fills ? .resizeAspectFill : .resizeAspect
    }

    func clear() {
        renderer.flush(removingDisplayedImage: true, completionHandler: nil)
        mirrorLock.withLock { mirror }?.flush(removingDisplayedImage: true, completionHandler: nil)
    }

    /// The same frames, also drawn on an external screen (AirPlay). One at a time.
    @MainActor func makeMirrorLayer() -> AVSampleBufferDisplayLayer {
        let layer = AVSampleBufferDisplayLayer()
        layer.videoGravity = .resizeAspect
        layer.backgroundColor = CGColor(gray: 0, alpha: 1)
        mirrorLock.withLock { mirror = layer.sampleBufferRenderer }
        return layer
    }

    @MainActor func removeMirrorLayer() {
        mirrorLock.withLock { mirror = nil }
    }

    var status: String {
        switch renderer.status {
        case .rendering: "rendering"
        case .failed: "failed \((renderer.error as NSError?)?.code ?? 0)"
        default: "idle"
        }
    }
}

/// Video from the console: decode → screen, and the newest frame (about 15 a second) → subtitle reader → TV.
/// Video never leaves the phone; only the translated text goes to the TV.
/// `@unchecked`: `decoder` is used on chiaki's video thread only, `subtitles` on `queue`, `gate` is locked.
nonisolated final class StreamPipeline: @unchecked Sendable {
    let display: FrameDisplay
    /// The subtitle session's own queue.
    let queue: DispatchQueue
    private let decoder = H264Decoder()
    private let subtitles: SubtitleSession
    private let settings: any SettingsStoring
    /// Used from the video thread (begin) and the subtitle queue (end).
    private let gate = OSAllocatedUnfairLock(initialState: FrameGate(interval: 1.0 / 15))
    private var decodeFailures = 0
    private let counters = OSAllocatedUnfairLock(initialState: Stats())

    /// What reached the phone and what came out of it, for the diagnostics overlay.
    struct Stats: Equatable, Sendable {
        var buffers = 0
        var bytes = 0
        var parameterOnly = 0
        var decoded = 0
        var errors = 0
        var lastError: String?
        var width = 0
        var height = 0
        var framesLost = 0
        var display = ""
    }

    var stats: Stats {
        var value = counters.withLock { $0 }
        value.display = display.status
        return value
    }

    init(display: FrameDisplay, subtitles: SubtitleSession, queue: DispatchQueue, settings: any SettingsStoring) {
        self.display = display
        self.queue = queue
        self.subtitles = subtitles
        self.settings = settings
    }

    func start() { queue.async { [subtitles] in subtitles.start() } }

    func stop() {
        queue.async { [subtitles] in subtitles.finish() }
        display.clear()
        decoder.invalidate()
    }

    /// chiaki's video callback. Returning false asks the console for a key frame.
    func receive(_ bytes: UnsafeBufferPointer<UInt8>, framesLost: Int32) -> Bool {
        let size = bytes.count
        counters.withLock {
            $0.buffers += 1
            $0.bytes += size
            $0.framesLost += Int(max(0, framesLost))
        }
        let picture: CVPixelBuffer?
        do {
            picture = try decoder.decode(bytes)
            decodeFailures = 0
        } catch H264Decoder.Failure.sessionLost {
            counters.withLock {
                $0.errors += 1
                $0.lastError = "decoder restarted"
            }
            return false
        } catch {
            decodeFailures += 1
            let first = bytes.prefix(8).map { String(format: "%02x", $0) }.joined(separator: " ")
            let message = "\(error) [\(size) B: \(first)]"
            counters.withLock {
                $0.errors += 1
                $0.lastError = message
            }
            return decodeFailures < 3
        }
        guard let picture else {
            counters.withLock { $0.parameterOnly += 1 }
            return true
        }
        let (width, height) = (CVPixelBufferGetWidth(picture), CVPixelBufferGetHeight(picture))
        counters.withLock {
            $0.decoded += 1
            $0.width = width
            $0.height = height
        }
        display.show(picture)
        read(picture)
        return true
    }

    /// The reader skips frames while it works, so it always reads the newest one.
    private func read(_ picture: CVPixelBuffer) {
        let now = ProcessInfo.processInfo.systemUptime
        guard gate.withLock({ $0.begin(at: now) }) else { return }
        let region = settings.load().remotePlay.region
        guard let (crop, screen) = SubtitleReader.crop(picture, orientation: .up, region: region) else {
            gate.withLock { $0.end() }
            return
        }
        queue.async { [self] in
            subtitles.handle(crop, screen: screen, orientation: .up)
            gate.withLock { $0.end() }
        }
    }
}

#endif
