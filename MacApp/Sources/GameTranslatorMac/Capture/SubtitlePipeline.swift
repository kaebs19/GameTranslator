import CoreGraphics
import CoreVideo
import Foundation
import os

/// One window frame in → the current subtitle out, translated. Same steps as the iPhone's remote play:
/// crop the region → skip unchanged → fast OCR (careful when unsure) → generations → phrase book,
/// memory, then the on-device model. A late translation of an older subtitle is thrown away.
/// `@unchecked`: everything mutable is used on `queue` only.
nonisolated final class SubtitlePipeline: @unchecked Sendable {
    struct Subtitle: Equatable, Sendable {
        var original: [String]
        var arabic: [String]
        /// Where the English is, in the window (normalized, top-left).
        var box: CGRect?
        var source: SubtitleTranslator.Source
    }

    enum Update: Equatable, Sendable {
        case shown(Subtitle)
        case cleared
        /// Read but not translatable (the languages are not downloaded yet).
        case untranslated([String])
    }

    /// What happened so far, shown in the control window: tells where a missing translation stops.
    struct Counters: Equatable, Sendable {
        var frames = 0
        var unchanged = 0
        var readings = 0
        var lastRead: [String] = []
        var translated = 0
        var failed = 0
        var lastError: String?
        /// Average brightness (0–255) and contrast of the last crop: a black picture means the
        /// window hides its content from capture.
        var brightness = 0
        var contrast = 0
        var frameSize = ""
        /// When the reading in progress began; a reading stuck for seconds stops everything after it.
        var readingSince: Date?
        /// Lines the server improved, and why the last request failed.
        var refined = 0
        var serverError: SubGGError?
    }

    let queue = DispatchQueue(label: "mac.subtitles", qos: .userInitiated)
    private let counters = OSAllocatedUnfairLock(initialState: Counters())
    var stats: Counters { counters.withLock { $0 } }
    private static let log = Logger(subsystem: "app.subgg.GameTranslatorMac", category: "pipeline")
    private let reader: SubtitleReader
    private let translator: SubtitleTranslator
    private let pair = LanguagePair(source: "en", target: "ar")
    private let onUpdate: @Sendable (Update) -> Void
    private var tracker = SubtitleTracker()
    private var refinement: (server: ServerRefinement, style: ServerSettings.Style)?
    /// The last subtitles, sent to the server as context (who speaks, what came before).
    private var recent: [String] = []
    private var region: CGRect
    /// Only boxes are mapped by the reader; a 16:9 "screen" makes its game mapping the identity.
    private static let identityScreen = CGSize(width: 1600, height: 900)

    init(region: CGRect, translator: SubtitleTranslator, onUpdate: @escaping @Sendable (Update) -> Void) {
        self.region = region
        self.translator = translator
        self.onUpdate = onUpdate
        let fast = OCRService(mode: .fast)
        let careful = OCRService(mode: .accurate)
        reader = SubtitleReader(
            fast: { try fast.recognize($0, orientation: $1, language: $2) },
            careful: { try careful.recognize($0, orientation: $1, language: $2) }
        )
    }

    /// `nil` turns the server off; it applies from the next subtitle.
    func setRefinement(_ server: ServerRefinement?, style: ServerSettings.Style) {
        queue.async { [self] in refinement = server.map { ($0, style) } }
    }

    func setRegion(_ region: CGRect) {
        queue.async { [self] in
            self.region = region
            reader.reset()
        }
    }

    /// On `queue`, from the capture.
    func handle(_ buffer: CVPixelBuffer) {
        counters.withLock { $0.frames += 1 }
        guard let (crop, _) = SubtitleReader.crop(buffer, orientation: .up, region: region) else {
            return note(error: "crop failed \(CVPixelBufferGetWidth(buffer))x\(CVPixelBufferGetHeight(buffer)) format \(CVPixelBufferGetPixelFormatType(buffer))")
        }
        let (brightness, contrast) = Self.levels(crop.pixels)
        let size = "\(CVPixelBufferGetWidth(buffer))x\(CVPixelBufferGetHeight(buffer))"
        let frame = counters.withLock {
            $0.brightness = brightness
            $0.contrast = contrast
            $0.frameSize = size
            return $0.frames
        }
        if frame % 50 == 1 {
            Self.log.notice("frame \(frame) \(size, privacy: .public) brightness \(brightness) contrast \(contrast)")
        }
        let result: SubtitleReader.Result
        counters.withLock { $0.readingSince = Date() }
        defer { counters.withLock { $0.readingSince = nil } }
        do {
            result = try reader.read(crop, orientation: .up, region: region, screen: Self.identityScreen, language: .english)
        } catch {
            return note(error: "OCR \(error)")
        }
        guard case .read(let reading) = result else {
            counters.withLock { $0.unchanged += 1 }
            return
        }
        counters.withLock {
            $0.readings += 1
            if !reading.texts.isEmpty { $0.lastRead = reading.texts }
        }
        if !reading.texts.isEmpty {
            Self.log.notice("read \(reading.texts.joined(separator: " | "), privacy: .public) in \(reading.milliseconds) ms")
        }
        switch tracker.update(reading.texts) {
        case .none: break
        case .cleared: onUpdate(.cleared)
        case .appeared(let generation, let texts): translate(texts, box: reading.box, generation: generation)
        }
    }

    /// Mean and spread of a sample of the pixels.
    static func levels(_ pixels: [UInt8]) -> (mean: Int, spread: Int) {
        guard !pixels.isEmpty else { return (0, 0) }
        let step = max(1, pixels.count / 4000)
        var low = 255, high = 0, sum = 0, count = 0
        for index in stride(from: 0, to: pixels.count, by: step) {
            let value = Int(pixels[index])
            low = min(low, value); high = max(high, value); sum += value; count += 1
        }
        return (sum / count, high - low)
    }

    private func note(error: String) {
        Self.log.error("\(error, privacy: .public)")
        counters.withLock { $0.lastError = error }
    }

    private func translate(_ texts: [String], box: CGRect?, generation: Int) {
        let translator = translator, pair = pair, refinement = refinement, context = recent
        recent = Array((recent + texts).suffix(3))
        Task { [self] in
            if let refinement, let known = await refinement.server.remembered(texts, pair: pair) {
                return deliver(texts, known, .server, box: box, generation: generation)
            }
            let instant = await translator.translate(texts, pair: pair)
            deliver(texts, instant?.lines, instant?.source, box: box, generation: generation)
            guard let refinement, instant?.source != .phraseBook else { return }
            switch await refinement.server.refine(texts, pair: pair, style: refinement.style, context: context) {
            case .refined(let lines):
                counters.withLock { $0.refined += 1; $0.serverError = nil }
                deliver(texts, lines, .server, box: box, generation: generation)
            case .failed(let error):
                Self.log.error("server: \(String(describing: error), privacy: .public)")
                counters.withLock { $0.serverError = error }
            }
        }
    }

    /// Shows a translation unless a newer subtitle has replaced this one meanwhile.
    private func deliver(
        _ texts: [String], _ lines: [String]?, _ source: SubtitleTranslator.Source?, box: CGRect?, generation: Int
    ) {
        queue.async { [self] in
            guard tracker.isCurrent(generation) else { return }
            guard let lines, let source else {
                Self.log.error("not translated: \(texts.joined(separator: " | "), privacy: .public)")
                counters.withLock { $0.failed += 1 }
                return onUpdate(.untranslated(texts))
            }
            Self.log.notice("translated by \(source.rawValue, privacy: .public)")
            counters.withLock { $0.translated += 1 }
            onUpdate(.shown(Subtitle(original: texts, arabic: lines, box: box, source: source)))
        }
    }
}
