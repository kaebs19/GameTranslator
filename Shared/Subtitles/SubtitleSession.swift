import CoreGraphics
import Foundation
import ImageIO

/// Remote play in the broadcast extension: reads the subtitle region, translates, and sends the
/// Arabic to the TV: straight to the Android TV app over the home network, or sealed through the
/// server to an LG page. Text to translate leaves the phone only if the user turned on server
/// translation: as a last resort, or for every line when they also chose it for console games (`Refinement`).
///
/// `@unchecked`: everything mutable is used on `queue` only.
nonisolated final class SubtitleSession: @unchecked Sendable {
    private let queue: DispatchQueue
    private let reader: SubtitleReader
    private let translator: SubtitleTranslator
    private let settings: any SettingsStoring
    private let report: (RemotePlayReport) -> Void
    private var tracker = SubtitleTracker(settles: true)
    private let refinement: Refinement?
    /// The last subtitles, sent along as context (who speaks, what came before).
    private var recent: [String] = []
    /// No requests before this moment: the server just failed or today's share is used up.
    private var refinesAfter: TimeInterval = 0
    private var connection: (any TVLinking)?
    private var pairedTV: PairedTV?
    private let pairs: any PairedTVStoring
    private var state = RemotePlayReport()
    private var lastTexts: [String] = []
    private var lastBox: CGRect?
    private var translating: Task<Void, Never>?
    /// The newest subtitle handed out by the tracker, when its English came, and when it went (`nil`: still there).
    private var newest = (generation: 0, appearedAt: 0.0, goneAt: Double?.none)
    /// Its first translation is still being made.
    private var isTranslating = false
    /// What the TV shows now, and since when.
    private var visible: Visible?
    private var position = TVSettings.Position.original
    private var clearing: DispatchWorkItem?
    private var dropping: DispatchWorkItem?
    /// Translated while the tracker waits for the line to be finished, so the wait costs nothing.
    private var early: (texts: [String], pair: LanguagePair, task: Task<SubtitleTranslator.Translation?, Never>)?
    private var detectedAt: [Int: Int] = [:]
    private var latency = RollingMedian()
    private var readTime = RollingMedian()
    private var lastStyle: TVWire.Style?

    /// The better translation that replaces the instant one about a second later.
    struct Refinement: Sendable {
        let server: ServerRefinement
        let style: ServerSettings.Style
        /// Wait after a failed request, so a server that is down is not asked for every line.
        static let pause: TimeInterval = 30
    }

    /// - Parameters:
    ///   - queue: The extension's processing queue; `handle` must be called on it.
    ///   - refinement: Only passed when the user turned it on for console games.
    ///   - report: Called on `queue` whenever what the app shows should change.
    init(
        queue: DispatchQueue, reader: SubtitleReader, translator: SubtitleTranslator,
        settings: any SettingsStoring, pairs: any PairedTVStoring,
        refinement: Refinement? = nil,
        report: @escaping (RemotePlayReport) -> Void
    ) {
        self.queue = queue
        self.reader = reader
        self.translator = translator
        self.settings = settings
        self.pairs = pairs
        self.refinement = refinement
        self.report = report
    }

    private struct Visible {
        let generation: Int
        let since: TimeInterval
        /// When reading it can start: after the unread line above it.
        let readFrom: TimeInterval
        let lines: [String]
        let originals: [String]
        /// Where the English is, whatever the chosen position.
        let box: CGRect?
        let isRTL: Bool
        /// The line before, still above this one until it can have been read.
        var above: Above?
    }

    private struct Above {
        let lines: [String]
        let originals: [String]
        let end: TimeInterval
    }

    // MARK: Lifecycle

    func start() {
        dispatchPrecondition(condition: .onQueue(queue))
        let translator = translator, pair = settings.load().pair
        Task { await translator.warmUp(pair: pair) }
        guard let (tv, secret) = pairs.load() else {
            state.tvState = .notPaired
            return publish()
        }
        pairedTV = tv
        state.tvName = tv.name
        let connection = tv.endpoint.connection(mode: .auth(secret: secret)) { [weak self] event in
            guard let self else { return }
            self.queue.async { self.handle(event) }
        }
        self.connection = connection
        sendStyleIfChanged()
        connection.start()
    }

    func finish() {
        forget()
        connection?.stop()
        connection = nil
        state = RemotePlayReport(tvState: pairedTV == nil ? .notPaired : .unreachable, tvName: pairedTV?.name)
        publish()
    }

    /// The app paused or cleared: forget the current subtitle and clear the TV.
    func reset() {
        reader.reset()
        lastTexts = []
        recent = []
        apply(tracker.update([]))
        apply(tracker.update([]))
        forget()
        clearNow(generation: tracker.generation)
    }

    /// Work still running must not bring a line back.
    private func forget() {
        translating?.cancel()
        early?.task.cancel()
        early = nil
        clearing?.cancel()
        clearing = nil
        dropping?.cancel()
        dropping = nil
        isTranslating = false
        newest.generation = -1
    }

    // MARK: Frames

    /// - Parameter crop: From `SubtitleReader.crop`, taken in the ReplayKit callback.
    func handle(_ crop: LumaImage, screen: CGSize, orientation: CGImagePropertyOrientation) {
        dispatchPrecondition(condition: .onQueue(queue))
        let current = settings.load()
        sendStyleIfChanged(current.tv.style)
        move(to: current.tv.position)
        let now = ProcessInfo.processInfo.systemUptime
        // One more letter hardly changes the picture; while a line is being typed every frame is read.
        if tracker.isSettling { reader.reset() }
        do {
            switch try reader.read(
                crop, orientation: orientation, region: current.remotePlay.region, screen: screen, language: current.source
            ) {
            case .unchanged:
                // Still counts: a subtitle that went away is cleared on the second empty reading.
                apply(tracker.update(lastTexts, at: now))
            case .read(let reading):
                readTime.add(reading.milliseconds)
                lastTexts = reading.texts
                lastBox = reading.box ?? lastBox
                apply(tracker.update(reading.texts, at: now))
            }
        } catch {
            apply(tracker.update([]))
        }
        translateEarly(pair: current.pair)
    }

    private func translateEarly(pair: LanguagePair) {
        guard let texts = tracker.startedLine, texts != early?.texts,
              texts.joined(separator: " ").split(separator: " ").count >= 3 else { return }
        early?.task.cancel()
        let translator = translator
        early = (texts, pair, Task { await translator.translate(texts, pair: pair) })
    }

    private func apply(_ change: SubtitleTracker.Change) {
        switch change {
        case .none:
            return
        case .appeared(let generation, let texts):
            detectedAt[generation] = TVConnection.now - Int(tracker.heldFor * 1000)
            if detectedAt.count > 32 { detectedAt = detectedAt.filter { $0.key > generation - 16 } }
            newest = (generation, ProcessInfo.processInfo.systemUptime - tracker.heldFor, nil)
            translate(texts, generation: generation, box: lastBox)
        case .cleared(let generation):
            newest.goneAt = ProcessInfo.processInfo.systemUptime
            // A short line can be gone before its translation is ready: it is still shown, then cleared.
            if visible != nil { clearWhenRead() } else if !isTranslating { clearNow(generation: generation) }
        }
    }

    // MARK: Clearing

    /// The Arabic comes later than the English, so it also goes later: see `SubtitleStay`.
    private func clearWhenRead() {
        clearing?.cancel()
        clearing = nil
        guard let visible, let goneAt = newest.goneAt else { return }
        let end = SubtitleStay.end(
            lines: visible.lines, shownAt: visible.since, readFrom: visible.readFrom, appearedAt: newest.appearedAt, goneAt: goneAt
        )
        let generation = tracker.generation, left = end - ProcessInfo.processInfo.systemUptime
        guard left > 0 else { return clearNow(generation: generation) }
        let work = DispatchWorkItem { [weak self] in self?.clearNow(generation: generation) }
        clearing = work
        queue.asyncAfter(deadline: .now() + left, execute: work)
    }

    private func clearNow(generation: Int) {
        clearing?.cancel()
        clearing = nil
        dropping?.cancel()
        dropping = nil
        visible = nil
        connection?.send(.clear(generation: generation))
        state.original = []
        state.translation = []
        state.box = nil
        state.missedTranslation = false
        publish()
    }

    private func translate(_ texts: [String], generation: Int, box: CGRect?) {
        translating?.cancel()
        let pair = settings.load().pair
        let translator = translator, context = recent
        let refinement = ProcessInfo.processInfo.systemUptime >= refinesAfter ? refinement : nil
        let server = self.refinement?.server
        recent = Array((recent + texts).suffix(3))
        isTranslating = true
        let ready = early.flatMap { $0.texts == texts && $0.pair == pair ? $0.task : nil }
        if ready == nil { early?.task.cancel() }
        early = nil
        translating = Task { [weak self] in
            let show: (SubtitleTranslator.Translation?) -> Void = { result in
                guard !Task.isCancelled, let self else { return }
                self.queue.async { self.deliver(result, texts: texts, generation: generation, box: box, pair: pair) }
            }
            if let settled = await translator.settled(texts, pair: pair) { return show(settled) }
            if let known = await server?.remembered(texts, pair: pair) {
                return show(.init(lines: await translator.corrected(known, of: texts, pair: pair), source: .server))
            }
            var instant = await ready?.value
            if instant == nil { instant = await translator.translate(texts, pair: pair) }
            show(instant)
            guard let refinement, !Task.isCancelled else { return }
            self?.refine(texts, instant?.lines, with: refinement, context: context, generation: generation, box: box, pair: pair)
        }
    }

    /// Not cancelled by the next subtitle: the answer is remembered for when the line comes back.
    private func refine(
        _ texts: [String], _ instant: [String]?, with refinement: Refinement, context: [String],
        generation: Int, box: CGRect?, pair: LanguagePair
    ) {
        let translator = translator
        Task { [weak self] in
            let outcome = await refinement.server.refine(texts, pair: pair, style: refinement.style, context: context)
            switch outcome {
            case .refined(let answer):
                let lines = await translator.corrected(answer, of: texts, pair: pair)
                guard lines != instant, let self else { return }
                self.queue.async {
                    self.deliver(
                        .init(lines: lines, source: .server), texts: texts, generation: generation, box: box, pair: pair,
                        isBetter: true
                    )
                }
            case .failed(let error):
                guard let self else { return }
                self.queue.async {
                    self.refinesAfter = error == .dailyLimit
                        ? .infinity : ProcessInfo.processInfo.systemUptime + Refinement.pause
                }
            }
        }
    }

    /// Only the newest subtitle is ever drawn.
    /// - Parameter isBetter: Replaces a line already shown; never brings back one that was cleared.
    private func deliver(
        _ result: SubtitleTranslator.Translation?, texts: [String], generation: Int, box: CGRect?, pair: LanguagePair,
        isBetter: Bool = false
    ) {
        guard generation == newest.generation else { return }
        if !isBetter { isTranslating = false }
        let now = ProcessInfo.processInfo.systemUptime
        if let goneAt = newest.goneAt, visible?.generation != generation,
           isBetter || result == nil || now - goneAt > SubtitleStay.latest {
            // Too late to be of use. An older line still up keeps its own time.
            if visible == nil, !isBetter { clearNow(generation: tracker.generation) }
            return
        }
        state.original = texts
        guard let result else {
            visible = nil
            dropAbove(at: nil, now: now)
            // Nothing is better than a wrong or stale line: the TV keeps showing nothing for this one.
            connection?.send(.clear(generation: generation))
            state.translation = []
            state.box = nil
            state.missedTranslation = true
            return publish()
        }
        // A better translation of the same line changes only its words.
        let same = visible.flatMap { $0.generation == generation ? $0 : nil }
        let above = same == nil ? unread(before: texts, result.lines, at: now) : same?.above
        let line = Visible(
            generation: generation, since: same?.since ?? now, readFrom: same?.readFrom ?? above?.end ?? now,
            lines: result.lines, originals: texts, box: box, isRTL: pair.isTargetRightToLeft, above: above
        )
        visible = line
        if same == nil { dropAbove(at: above?.end, now: now) }
        position = settings.load().tv.position
        state.source = result.source
        state.missedTranslation = false
        draw(line)
        clearWhenRead()
    }

    /// What is on screen and could not be read yet when the next line comes. Lines that are also in the new
    /// text (a scrolling caption, a line that grew or was read better) are not repeated.
    private func unread(before texts: [String], _ lines: [String], at now: TimeInterval) -> Above? {
        guard let old = visible, old.lines.count == old.originals.count,
              let end = SubtitleStay.carryEnd(readFrom: old.readFrom, lines: old.lines, now: now) else { return nil }
        let kept = zip(old.lines, old.originals).filter { pair in
            !texts.contains { SubtitleTracker.isRevision($0, of: pair.1) }
        }
        let letters = (kept.map(\.0) + lines).reduce(0) { $0 + $1.count }
        guard !kept.isEmpty, kept.count + lines.count <= 4,
              Double(letters) * (lastStyle?.scale ?? 1) <= Double(SubtitleStay.mostLetters) else { return nil }
        return Above(lines: kept.map(\.0), originals: kept.map(\.1), end: end)
    }

    private func dropAbove(at end: TimeInterval?, now: TimeInterval) {
        dropping?.cancel()
        dropping = nil
        guard let end else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.visible?.above != nil else { return }
            self.visible?.above = nil
            if let line = self.visible { self.draw(line) }
        }
        dropping = work
        queue.asyncAfter(deadline: .now() + end - now, execute: work)
    }

    private func draw(_ line: Visible) {
        let lines = (line.above?.lines ?? []) + line.lines
        let letters = Double(lines.reduce(0) { $0 + $1.count }) * (lastStyle?.scale ?? 1)
        let place = SubtitleStay.widened(position.box(for: line.box), letters: Int(letters))
        connection?.send(.show(
            generation: line.generation, lines: lines, originals: (line.above?.originals ?? []) + line.originals,
            box: place, isRTL: line.isRTL
        ))
        state.translation = lines
        state.box = place
        publish()
    }

    /// The user picked another place while playing: the line on screen moves at once.
    private func move(to position: TVSettings.Position) {
        guard position != self.position else { return }
        self.position = position
        if let visible { draw(visible) }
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
