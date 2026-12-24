#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import CoreGraphics
import Foundation
import Observation

/// The game picture from the console, inside the app, with its subtitles translated and sent to the TV.
@Observable
final class StreamViewModel {
    enum State: Equatable {
        case idle
        case waking
        case connecting
        case streaming
        /// No console is linked yet.
        case notLinked
        case needsLoginPIN
        /// Today's free minutes are used up; the subscription removes the limit.
        case outOfTime
        case ended(String)
        case failed(String)
    }

    private(set) var state = State.idle
    private(set) var report: RemotePlayReport? {
        didSet { if report?.translation.isEmpty == false { translatedThisSession = true } }
    }
    /// Set after a play that showed Arabic, when it is a good moment to ask for a rating.
    var asksForReview = false
    @ObservationIgnored private var translatedThisSession = false
    /// chiaki's last messages, shown when connecting fails or takes too long.
    private(set) var diagnostics: [String] = []
    /// Live counters while streaming; shown when no picture has appeared, or on request.
    private(set) var stats: StreamPipeline.Stats?
    var showsStats = false
    /// Shows the subtitle area over the picture, to move it onto the English while playing.
    var showsRegion = false
    /// The buttons over the picture; a tap on the picture hides or shows them.
    var showsControls = true

    enum SnapshotState: Equatable { case idle, saving, saved, failed }
    private(set) var snapshot = SnapshotState.idle

    /// How the Arabic line on the phone is sized.
    enum TextSize: String, CaseIterable, Sendable { case small, medium, large }

    /// Remembered between plays.
    var fillsScreen: Bool {
        didSet {
            preferences.set(fillsScreen, forKey: Key.fills)
            display.setFills(fillsScreen)
        }
    }
    var textSize: TextSize {
        didSet { preferences.set(textSize.rawValue, forKey: Key.textSize) }
    }

    private enum Key {
        static let fills = "stream.fillsScreen"
        static let textSize = "stream.textSize"
    }
    let display: FrameDisplay

    private let consoles: any RegisteredConsoleStoring
    private let settings: any SettingsStoring
    private let makeTranslator: () -> SubtitleTranslator
    /// `nil` unless the user turned on better translation for console games.
    private let makeRefinement: () -> SubtitleSession.Refinement?
    private let keepScreenOn: (Bool) -> Void
    /// Today's free time; the stream stops when it runs out.
    private let allowance: (any TranslationTimeGating)?
    private let photos: any PhotoLibraryProviding
    private let reviewPrompt: (any ReviewPrompting)?
    private let preferences: UserDefaults
    @ObservationIgnored private var session: RemotePlaySession?
    @ObservationIgnored private var pipeline: StreamPipeline?
    @ObservationIgnored private var watchdog: Task<Void, Never>?
    /// The console normally answers within a few seconds.
    static let connectLimit: Duration = .seconds(25)

    init(
        consoles: any RegisteredConsoleStoring, settings: any SettingsStoring,
        makeTranslator: @escaping () -> SubtitleTranslator,
        makeRefinement: @escaping () -> SubtitleSession.Refinement? = { nil }, keepScreenOn: @escaping (Bool) -> Void,
        allowance: (any TranslationTimeGating)? = nil,
        photos: any PhotoLibraryProviding = SystemPhotoLibrary(),
        preferences: UserDefaults = .standard,
        makeSubscription: (() -> SubscriptionViewModel)? = nil,
        reviewPrompt: (any ReviewPrompting)? = nil
    ) {
        self.reviewPrompt = reviewPrompt
        self.makeSubscription = makeSubscription
        self.consoles = consoles
        self.settings = settings
        self.makeTranslator = makeTranslator
        self.makeRefinement = makeRefinement
        self.keepScreenOn = keepScreenOn
        self.allowance = allowance
        display = FrameDisplay()
        storedRegion = settings.load().remotePlay.region
        self.photos = photos
        self.preferences = preferences
        fillsScreen = preferences.bool(forKey: Key.fills)
        textSize = preferences.string(forKey: Key.textSize).flatMap(TextSize.init) ?? .medium
        display.setFills(fillsScreen)
    }

    /// For the upgrade chip: minutes left today, or nil for subscribers (and when nothing counts time).
    var freeMinutesLeft: Int? {
        guard let allowance, !allowance.isSubscribed else { return nil }
        return allowance.freeMinutesLeft
    }

    /// The "a few minutes left" banner shows once per play, from this many minutes.
    static let lowTimeMinutes = 5
    var dismissedLowTime = false
    var showsLowTime: Bool {
        guard !dismissedLowTime, state == .streaming, let left = freeMinutesLeft else { return false }
        return left <= Self.lowTimeMinutes
    }

    /// Opens the subscription offer over the game.
    let makeSubscription: (() -> SubscriptionViewModel)?

    private func runOutOfTime() {
        stop()
        state = .outOfTime
    }

    /// Saves the current game picture, with the Arabic drawn over the English, to Photos.
    func takeSnapshot() {
        guard snapshot != .saving, state == .streaming else { return }
        snapshot = .saving
        let lines = report?.translation ?? []
        let box = report?.box
        display.captureNext { [weak self] picture in
            let data = picture.flatMap { StreamSnapshot.jpeg($0, lines: lines, box: box) }
            Task { @MainActor in await self?.save(data) }
        }
        // No frame within 3 seconds (the stream stopped): give up instead of waiting forever.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if self?.snapshot == .saving { self?.finishSnapshot(.failed) }
        }
    }

    private func save(_ data: Data?) async {
        guard snapshot == .saving else { return }
        guard let data else { return finishSnapshot(.failed) }
        do {
            try await photos.save(data)
            finishSnapshot(.saved)
        } catch {
            finishSnapshot(.failed)
        }
    }

    private func finishSnapshot(_ result: SnapshotState) {
        snapshot = result
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if self?.snapshot == result { self?.snapshot = .idle }
        }
    }

    /// Where subtitles are read, in the game picture (normalized, top-left).
    /// Saved at once: the pipeline reads it again on the next frame, so moving the box works while playing.
    var region: CGRect {
        get { storedRegion }
        set {
            storedRegion = RemotePlaySettings.clamped(newValue)
            var current = settings.load()
            current.remotePlay.region = storedRegion
            settings.save(current)
        }
    }
    private var storedRegion: CGRect

    /// How the translation looks on a TV; the AirPlay screen draws it the same way as the TV app.
    var subtitleStyle: TVWire.Style { settings.load().tv.style }

    func start() {
        guard session == nil, state != .waking else { return }
        storedRegion = settings.load().remotePlay.region
        guard let console = consoles.load() else { return state = .notLinked }
        if let allowance, !allowance.begin(.remotePlay, onRunOut: { [weak self] in self?.runOutOfTime() }) {
            return state = .outOfTime
        }
        report = nil
        dismissedLowTime = false
        diagnostics = []
        state = .connecting
        Task { await wakeIfNeeded(console) }
    }

    /// A console in rest mode is woken first; Remote Play refuses it until it is up.
    private func wakeIfNeeded(_ console: RegisteredConsole) async {
        let current = await Task.detached { ConsoleDiscovery.state(of: console) }.value
        if current == .standby {
            state = .waking
            _ = await Task.detached { ConsoleDiscovery.wake(console) }.value
            for _ in 0..<15 {
                try? await Task.sleep(for: .seconds(2))
                guard state == .waking else { return }
                if await Task.detached(operation: { ConsoleDiscovery.state(of: console) }).value == .ready { break }
            }
            guard state == .waking else { return }
            state = .connecting
        }
        connect(console)
    }

    private func connect(_ console: RegisteredConsole) {
        let pipeline = makePipeline()
        self.pipeline = pipeline
        let session = RemotePlaySession(
            onEvent: { [weak self] event in
                DispatchQueue.main.async { self?.handle(event) }
            },
            onVideo: { bytes, lost in pipeline.receive(bytes, framesLost: lost) }
        )
        self.session = session
        do {
            try session.start(console)
            pipeline.start()
            keepScreenOn(true)
            watchdog = Task { [weak self] in
                try? await Task.sleep(for: Self.connectLimit)
                guard let self, !Task.isCancelled, self.state == .connecting else { return }
                self.diagnostics = session.recentLog
                self.stop()
                self.state = .failed(String(localized: .streamTimedOut))
            }
        } catch {
            self.session = nil
            self.pipeline = nil
            state = .failed(String(describing: error))
        }
    }

    func stop() {
        if translatedThisSession {
            translatedThisSession = false
            if reviewPrompt?.recordSuccess() == true { asksForReview = true }
        }
        allowance?.end(.remotePlay)
        watchdog?.cancel()
        watchdog = nil
        if let session { diagnostics = session.recentLog }
        if let pipeline { stats = pipeline.stats }
        session?.stop()
        pipeline?.stop()
        session = nil
        pipeline = nil
        keepScreenOn(false)
        if [.waking, .connecting, .streaming].contains(state) { state = .idle }
    }

    /// Once a second while streaming. Opens the counters by itself if no picture came after 4 seconds.
    private func watchStats() {
        watchdog = Task { [weak self] in
            var seconds = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, let pipeline = self.pipeline, self.state == .streaming else { return }
                self.stats = pipeline.stats
                seconds += 1
                if seconds == 4, pipeline.stats.decoded == 0 { self.showsStats = true }
            }
        }
    }

    /// Counters and chiaki's log, for "Copy details".
    var detailsText: String {
        var lines = diagnostics
        if let stats {
            lines.insert("buffers \(stats.buffers) (\(stats.bytes) B), headers \(stats.parameterOnly), decoded \(stats.decoded) \(stats.width)x\(stats.height), errors \(stats.errors), lost \(stats.framesLost), display \(stats.display)", at: 0)
            if let error = stats.lastError { lines.insert("last error: \(error)", at: 1) }
        }
        return lines.joined(separator: "\n")
    }

    private func makePipeline() -> StreamPipeline {
        let queue = DispatchQueue(label: "remote-play.subtitles", qos: .userInitiated)
        let fast = OCRService(mode: .fast)
        let careful = OCRService(mode: .accurate)
        let subtitles = SubtitleSession(
            queue: queue,
            reader: SubtitleReader(
                fast: { try fast.recognize($0, orientation: $1, language: $2) },
                careful: { try careful.recognize($0, orientation: $1, language: $2) }
            ),
            translator: makeTranslator(), settings: settings, pairs: AppGroupPairedTVStore(),
            refinement: makeRefinement(),
            report: { [weak self] report in
                DispatchQueue.main.async { self?.report = report }
            }
        )
        return StreamPipeline(display: display, subtitles: subtitles, queue: queue, settings: settings)
    }

    private func handle(_ event: RemotePlaySession.Event) {
        switch event {
        case .connected:
            watchdog?.cancel()
            state = .streaming
            watchStats()
        case .needsLoginPIN:
            state = .needsLoginPIN
            stop()
        case .ended(let reason, let isError):
            allowance?.end(.remotePlay)
            watchdog?.cancel()
            if let session { diagnostics = session.recentLog }
            session = nil
            pipeline?.stop()
            pipeline = nil
            keepScreenOn(false)
            state = isError ? .failed(reason) : .ended(reason)
        }
    }
}

#endif
