import CoreGraphics
import Foundation
import ImageIO

/// Remote play in the broadcast extension: reads the subtitle region, translates, and sends the
/// Arabic straight to the TV app over the home network. Nothing goes through the internet unless
/// the user turned on server translation, and even then only as a last resort.
///
/// `@unchecked`: everything mutable is used on `queue` only.
nonisolated final class SubtitleSession: @unchecked Sendable {
    private let queue: DispatchQueue
    private let reader: SubtitleReader
    private let translator: SubtitleTranslator
    private let settings: any SettingsStoring
    private let report: (RemotePlayReport) -> Void
    private var tracker = SubtitleTracker()
    private var connection: TVConnection?
    private var pairedTV: PairedTV?
    private let pairs: any PairedTVStoring
    private var state = RemotePlayReport()
    private var lastTexts: [String] = []
    private var lastBox: CGRect?
    private var translating: Task<Void, Never>?
    private var detectedAt: [Int: Int] = [:]
    private var latency = RollingMedian()
    private var readTime = RollingMedian()
    private var lastStyle: TVWire.Style?

    /// - Parameters:
    ///   - queue: The extension's processing queue; `handle` must be called on it.
    ///   - report: Called on `queue` whenever what the app shows should change.
    init(
        queue: DispatchQueue, reader: SubtitleReader, translator: SubtitleTranslator,
        settings: any SettingsStoring, pairs: any PairedTVStoring,
        report: @escaping (RemotePlayReport) -> Void
    ) {
        self.queue = queue
        self.reader = reader
        self.translator = translator
        self.settings = settings
        self.pairs = pairs
        self.report = report
    }

    // MARK: Lifecycle

    func start() {
        dispatchPrecondition(condition: .onQueue(queue))
        guard let (tv, secret) = pairs.load() else {
            state.tvState = .notPaired
            return publish()
        }
        pairedTV = tv
        state.tvName = tv.name
        let connection = TVConnection(
            endpoint: .init(host: tv.host, port: tv.port, serviceName: tv.serviceName),
            mode: .auth(secret: secret), phoneID: PhoneIdentity.id, phoneName: "iPhone"
        ) { [weak self] event in
            guard let self else { return }
            self.queue.async { self.handle(event) }
        }
        self.connection = connection
        sendStyleIfChanged()
        connection.start()
    }

    func finish() {
        translating?.cancel()
        connection?.stop()
        connection = nil
        state = RemotePlayReport(tvState: pairedTV == nil ? .notPaired : .unreachable, tvName: pairedTV?.name)
        publish()
    }

    /// The app paused or cleared: forget the current subtitle and clear the TV.
    func reset() {
        reader.reset()
        lastTexts = []
        apply(tracker.update([]))
        apply(tracker.update([]))
    }

    // MARK: Frames

    /// - Parameter crop: From `SubtitleReader.crop`, taken in the ReplayKit callback.
    func handle(_ crop: LumaImage, screen: CGSize, orientation: CGImagePropertyOrientation) {
        dispatchPrecondition(condition: .onQueue(queue))
        let current = settings.load()
        sendStyleIfChanged(current.tv.style)
        do {
            switch try reader.read(
                crop, orientation: orientation, region: current.remotePlay.region, screen: screen, language: current.source
            ) {
            case .unchanged:
                // Still counts: a subtitle that went away is cleared on the second empty reading.
                apply(tracker.update(lastTexts))
            case .read(let reading):
                readTime.add(reading.milliseconds)
                lastTexts = reading.texts
                lastBox = reading.box ?? lastBox
                apply(tracker.update(reading.texts))
            }
        } catch {
            apply(tracker.update([]))
        }
    }

    private func apply(_ change: SubtitleTracker.Change) {
        switch change {
        case .none:
            return
        case .appeared(let generation, let texts):
            detectedAt[generation] = TVConnection.now
            if detectedAt.count > 32 { detectedAt = detectedAt.filter { $0.key > generation - 16 } }
            translate(texts, generation: generation, box: lastBox)
        case .cleared(let generation):
            translating?.cancel()
            connection?.send(.clear(generation: generation))
            state.original = []
            state.translation = []
            state.box = nil
            state.missedTranslation = false
            publish()
        }
    }

    private func translate(_ texts: [String], generation: Int, box: CGRect?) {
        translating?.cancel()
        let pair = settings.load().pair
        let translator = translator
        translating = Task { [weak self] in
            let result = await translator.translate(texts, pair: pair)
            guard !Task.isCancelled, let self else { return }
            self.queue.async { self.deliver(result, texts: texts, generation: generation, box: box, pair: pair) }
        }
    }

    /// Only the newest subtitle is ever drawn.
    private func deliver(
        _ result: SubtitleTranslator.Translation?, texts: [String], generation: Int, box: CGRect?, pair: LanguagePair
    ) {
        guard tracker.isCurrent(generation) else { return }
        state.original = texts
        guard let result else {
            // Nothing is better than a wrong or stale line: the TV keeps showing nothing for this one.
            connection?.send(.clear(generation: generation))
            state.translation = []
            state.box = nil
            state.missedTranslation = true
            return publish()
        }
        connection?.send(.show(
            generation: generation, lines: result.lines, originals: texts, box: box, isRTL: pair.isTargetRightToLeft
        ))
        state.translation = result.lines
        state.box = box
        state.source = result.source
        state.missedTranslation = false
        publish()
    }

    // MARK: TV

    private func handle(_ event: TVConnection.Event) {
        switch event {
        case .connecting:
            if state.tvState != .connected { state.tvState = .connecting }
        case .ready(_, let name):
            state.tvState = .connected
            if !name.isEmpty, var tv = pairedTV, tv.name != name {
                tv.name = name
                pairedTV = tv
                pairs.update(tv)
                state.tvName = name
            }
        case .paired, .resolved:
            return
        case .failed(.refused):
            state.tvState = .refused
        case .failed:
            state.tvState = .unreachable
        case .roundTrip:
            return
        case .shown(let generation, _):
            guard let start = detectedAt.removeValue(forKey: generation) else { return }
            latency.add(TVConnection.now - start)
            state.latency = latency.median
        }
        publish()
    }

    private func sendStyleIfChanged(_ style: TVWire.Style? = nil) {
        let style = style ?? settings.load().tv.style
        guard style != lastStyle else { return }
        lastStyle = style
        connection?.send(.style(style))
    }

    private func publish() {
        state.readTime = readTime.median
        state.updated = .now
        report(state)
    }
}
