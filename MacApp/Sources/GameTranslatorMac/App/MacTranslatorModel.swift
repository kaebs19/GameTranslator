import AppKit
import Foundation
import Observation

/// The Mac app's state: which window is read, where its subtitles are, and what the overlay shows.
@MainActor @Observable
final class MacTranslatorModel {
    enum Status: Equatable {
        case idle
        case running
        case needsPermission
        case failed(String)
    }

    private(set) var windows: [GameWindow] = []
    var selectedID: CGWindowID?
    private(set) var status = Status.idle
    private(set) var subtitle: SubtitlePipeline.Subtitle?
    /// English that was read but could not be translated: the languages are probably not downloaded.
    private(set) var untranslated: [String]?
    /// Live counters while running.
    private(set) var stats = SubtitlePipeline.Counters()
    var region: CGRect { didSet { regionChanged() } }
    var fontSize: Double { didSet { defaults.set(fontSize, forKey: Keys.fontSize); overlay.refresh() } }
    /// Also works before starting, so the area can be placed over the English first.
    var showsRegion = false { didSet { previewChanged() } }
    /// Draws a dark box behind the Arabic that covers the English underneath.
    var coversEnglish: Bool { didSet { defaults.set(coversEnglish, forKey: Keys.covers); overlay.refresh() } }

    /// The server's better translation (SubGG). Off by default: until the user turns it on, nothing
    /// leaves the Mac.
    var refines: Bool { didSet { defaults.set(refines, forKey: Keys.refines); refinementChanged() } }
    var style: ServerSettings.Style { didSet { defaults.set(style.rawValue, forKey: Keys.style); refinementChanged() } }

    /// 30 free minutes a day; unlimited with the subscription (shared with the iPhone app).
    let allowance = TranslationAllowance(store: UserDefaultsDailyUsageStore())
    let subscriptions = SubscriptionStore()
    /// The subscription offer is open.
    var showsSubscription = false

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var capture: WindowCapture?
    @ObservationIgnored private var pipeline: SubtitlePipeline?
    @ObservationIgnored private var follow: Timer?
    @ObservationIgnored private(set) var windowFrame: CGRect?
    @ObservationIgnored lazy var overlay = OverlayController(model: self)
    @ObservationIgnored private let translator = SubtitleTranslator(
        phrases: .bundled,
        memory: TranslationCache(fileURL: URL.applicationSupportDirectory.appending(path: "GameTranslatorMac/translation-cache.json")),
        device: SubtitleTranslator.systemDevice(),
        server: nil
    )
    @ObservationIgnored private lazy var server = ServerRefinement.subgg(
        // The anonymous device token is kept in this Mac's Keychain.
        SubGGClient(tokens: KeychainKeyStore(account: "subggDevice")),
        memory: TranslationCache(fileURL: URL.applicationSupportDirectory.appending(path: "GameTranslatorMac/server-cache.json"))
    )

    /// Subtitles usually sit in the lower third of the game picture, some right at the bottom edge.
    nonisolated static let defaultRegion = CGRect(x: 0.08, y: 0.7, width: 0.84, height: 0.29)

    private enum Keys {
        static let region = "region", fontSize = "fontSize", covers = "coversEnglish"
        static let refines = "refines", style = "serverStyle"
    }

    init() {
        let stored = UserDefaults.standard.string(forKey: Keys.region).map(NSRectFromString) ?? .zero
        region = stored.isEmpty ? Self.defaultRegion : OverlayGeometry.clamped(stored)
        let size = UserDefaults.standard.double(forKey: Keys.fontSize)
        fontSize = size > 0 ? size : 28
        coversEnglish = UserDefaults.standard.object(forKey: Keys.covers) as? Bool ?? true
        refines = UserDefaults.standard.bool(forKey: Keys.refines)
        style = UserDefaults.standard.string(forKey: Keys.style).flatMap(ServerSettings.Style.init(rawValue:)) ?? .standard
        let allowance = allowance
        subscriptions.onChange = { allowance.isSubscribed = $0 }
        subscriptions.start()
    }

    private func refinementChanged() {
        pipeline?.setRefinement(refines ? server : nil, style: style)
    }

    var isRunning: Bool { status == .running }
    var selected: GameWindow? { windows.first { $0.id == selectedID } }

    func refreshWindows() async {
        do {
            windows = try await WindowCapture.windows()
            // A game window that appeared since the last look wins over whatever was picked by default.
            if selected == nil || (selected?.isLikelyGame == false && windows.contains(where: \.isLikelyGame)) {
                selectedID = windows.first?.id
            }
            if status == .needsPermission { status = .idle }
        } catch {
            status = .needsPermission
        }
    }

    func start() async {
        guard let window = selected, capture == nil else { return }
        guard allowance.begin(.mac, onRunOut: { [weak self] in self?.timeRanOut() }) else {
            return showsSubscription = true
        }
        let pipeline = SubtitlePipeline(region: region, translator: translator) { [weak self] update in
            Task { @MainActor in self?.apply(update) }
        }
        let capture = WindowCapture(
            queue: pipeline.queue,
            onFrame: { pipeline.handle($0) },
            onStop: { [weak self] error in Task { @MainActor in self?.captureStopped(error) } }
        )
        do {
            let scale = NSScreen.main?.backingScaleFactor ?? 2
            try await capture.start(window, scale: scale)
        } catch {
            allowance.end(.mac)
            status = (error as NSError).domain == "com.apple.ScreenCaptureKit.SCStreamErrorDomain" ? .needsPermission : .failed(error.localizedDescription)
            return
        }
        self.pipeline = pipeline
        self.capture = capture
        refinementChanged()
        status = .running
        windowFrame = window.frame
        startFollowing()
    }

    private func startFollowing() {
        overlay.show()
        follow?.invalidate()
        follow = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.followWindow() }
        }
    }

    private func previewChanged() {
        if isRunning { return overlay.refresh() }
        if showsRegion, let window = selected {
            windowFrame = window.frame
            startFollowing()
        } else {
            follow?.invalidate()
            follow = nil
            overlay.hide()
        }
    }

    /// Picking another window moves the preview there.
    func selectionChanged() {
        guard !isRunning, showsRegion else { return }
        previewChanged()
    }

    func stop() async {
        allowance.end(.mac)
        follow?.invalidate()
        follow = nil
        await capture?.stop()
        capture = nil
        pipeline = nil
        subtitle = nil
        untranslated = nil
        overlay.hide()
        if status == .running { status = .idle }
        if showsRegion { previewChanged() }
    }

    private func timeRanOut() {
        showsSubscription = true
        Task { await stop() }
    }

    func resetRegion() { region = Self.defaultRegion }

    private func apply(_ update: SubtitlePipeline.Update) {
        guard isRunning else { return }
        switch update {
        case .shown(let value): subtitle = value; untranslated = nil
        case .cleared: subtitle = nil
        case .untranslated(let texts): subtitle = nil; untranslated = texts
        }
        overlay.refresh()
    }

    private func captureStopped(_ error: Error?) {
        guard isRunning else { return }
        Task {
            await stop()
            status = .failed(error?.localizedDescription ?? "")
        }
    }

    /// The overlay follows the game window when it moves or resizes, and hides while it is minimized.
    private func followWindow() {
        if let pipeline { stats = pipeline.stats }
        guard let id = selectedID,
              let info = (CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]])?.first,
              let bounds = info[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: bounds) else {
            overlay.hide()
            return
        }
        let onScreen = info[kCGWindowIsOnscreen as String] as? Bool ?? false
        if frame != windowFrame {
            windowFrame = frame
            overlay.refresh()
        }
        onScreen ? overlay.show() : overlay.hide()
    }

    private func regionChanged() {
        let clamped = OverlayGeometry.clamped(region)
        if clamped != region { region = clamped; return }
        defaults.set(NSStringFromRect(region), forKey: Keys.region)
        pipeline?.setRegion(region)
        overlay.refresh()
    }
}
