import AVFoundation
import UIKit
import UserNotifications

/// Composition root: the only place that picks concrete services.
final class AppDependencies {
    let router = AppRouter.shared
    let interface = InterfaceLanguageModel()
    let translationService: TranslationService
    /// Lives as long as the process: Live Activity buttons use it without any view.
    let liveViewModel: LiveViewModel
    let tvLink: TVLink
    /// Free daily time for live modes, unlimited while subscribed.
    let allowance = TranslationAllowance(store: UserDefaultsDailyUsageStore())
    let subscriptions = SubscriptionStore()
    private let notificationTaps: NotificationTapHandler
    private let notifications: any NotificationProviding
    private let cache: TranslationCache
    private let settings: any SettingsStoring
    private let recognizer: any TextRecognizing
    private let photos: any PhotoLibraryProviding
    private let history: HistoryStore
    private let keys: any KeyStoring = KeychainKeyStore()
    private let reviewPrompt: any ReviewPrompting = ReviewPrompt()
    private let corrections = CorrectionStore()
    #if REMOTE_PLAY
    private let consoleStore: any RegisteredConsoleStoring = KeychainConsoleStore()
    #endif
    private let cloudTranslator: any CloudTranslating = GoogleCloudTranslator()
    private let refiner: ServerRefiner

    init() {
        cache = TranslationCache()
        settings = UserDefaultsSettingsStore()
        history = HistoryStore(settings: settings)
        recognizer = OCRService(mode: .accurate)
        refiner = ServerRefiner(server: SubGGClient(), settings: settings, cache: cache)
        photos = SystemPhotoLibrary()
        notifications = SystemNotificationService()
        translationService = TranslationService(
            cache: cache,
            cloud: CloudFallback(translator: cloudTranslator, keys: keys, settings: settings),
            corrections: corrections
        )
        liveViewModel = LiveViewModel(
            feed: Self.makeFeed(settings: settings), translator: translationService, settings: settings,
            activity: SystemLiveActivityController(), notifications: notifications, history: history,
            isAppActive: { UIApplication.shared.applicationState == .active }, allowance: allowance
        )
        tvLink = TVLink(store: AppGroupPairedTVStore(), settings: settings, channel: LiveChannel.appGroup())
        let allowance = allowance
        subscriptions.onChange = { allowance.isSubscribed = $0 }
        notificationTaps = NotificationTapHandler { AppRouter.shared.open(.live) }
        // Both must be in place before launch finishes, or a tap that started the app is lost.
        UNUserNotificationCenter.current().delegate = notificationTaps
        LiveActions.handler = liveViewModel
    }

    private static func makeFeed(settings: any SettingsStoring) -> any LiveFeed {
        let broadcast = AppGroupLiveFeed()
        #if canImport(ScreenCaptureKit)
        if #available(iOS 27, *), supportsScreenCapture {
            return SwitchingLiveFeed(broadcast: broadcast, inApp: ScreenCaptureFeed(), settings: settings)
        }
        #endif
        return broadcast
    }

    private static var supportsScreenCapture: Bool {
        #if canImport(ScreenCaptureKit)
        if #available(iOS 27, *) { return ScreenCaptureSession.isAvailable }
        #endif
        return false
    }

    func makeInstantTranslateViewModel() -> InstantTranslateViewModel {
        InstantTranslateViewModel(
            translator: translationService,
            recognizer: recognizer,
            photos: photos,
            settings: settings,
            history: history,
            refiner: refiner,
            reviewPrompt: reviewPrompt
        )
    }

    func makeHistoryViewModel() -> HistoryViewModel { HistoryViewModel(store: history) }

    func makeCloudSettingsViewModel() -> CloudSettingsViewModel {
        CloudSettingsViewModel(store: settings, keys: keys, translator: cloudTranslator)
    }

    func makeCameraViewModel() -> CameraViewModel {
        CameraViewModel(
            camera: SystemCamera(), translator: translationService, languages: translationService,
            speaker: SystemSpeaker(), settings: settings, history: history, tv: tvLink, refiner: refiner,
            readableLanguages: recognizer.readableLanguages, allowance: allowance,
            keepScreenOn: { UIApplication.shared.isIdleTimerDisabled = $0 }
        )
    }

    func makeDevicesViewModel() -> DevicesViewModel {
        let cameraAccess: () -> DevicesViewModel.CameraAccess = {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: .allowed
            case .notDetermined: .notAsked
            default: .denied
            }
        }
        #if REMOTE_PLAY
        let consoles = consoleStore, tv = tvLink
        return DevicesViewModel(
            allowance: allowance, live: liveViewModel, settings: settings, languages: translationService,
            cameraAccess: cameraAccess, consoleName: { consoles.load()?.name }, tvName: { tv.paired?.name }
        )
        #else
        return DevicesViewModel(
            allowance: allowance, live: liveViewModel, settings: settings, languages: translationService,
            cameraAccess: cameraAccess
        )
        #endif
    }

    func makeSubscriptionViewModel() -> SubscriptionViewModel {
        SubscriptionViewModel(store: subscriptions, allowance: allowance)
    }

    func makeTranslationResultViewModel(_ result: TranslationResult) -> TranslationResultViewModel {
        TranslationResultViewModel(result: result, photos: photos, corrections: corrections)
    }

    #if REMOTE_PLAY
    func makePlayHomeViewModel() -> PlayHomeViewModel {
        let live = liveViewModel
        return PlayHomeViewModel(
            tv: tvLink, consoles: consoleStore, settings: settings, languages: translationService,
            isBroadcastRunning: { live.isRunning }
        )
    }

    func makeConsoleSetupViewModel() -> ConsoleSetupViewModel { ConsoleSetupViewModel(store: consoleStore) }

    /// The app is open while the game streams, so the normal translation service (with its view host) is used.
    func makeStreamViewModel() -> StreamViewModel {
        let service = translationService
        let cache = cache
        let settings = settings
        let corrections = corrections
        let allowance = allowance
        return StreamViewModel(
            consoles: consoleStore, settings: settings,
            makeTranslator: {
                let current = settings.load()
                let server = SubGGClient()
                let style = current.server.style
                let viaServer: SubtitleTranslator.Translate? = current.server.isEnabled
                    ? { @Sendable texts, pair in try await server.translate(texts, pair: pair, style: style, context: []) }
                    : nil
                return SubtitleTranslator(
                    phrases: .bundled, corrections: corrections, memory: cache,
                    device: { @Sendable texts, pair in try await service.translations(for: texts, pair: pair) },
                    server: viaServer
                )
            },
            makeRefinement: {
                let server = settings.load().server
                guard server.isEnabled, server.refinesGames, allowance.isSubscribed else { return nil }
                let memory = Self.serverCache(server.style)
                return .init(server: .subgg(SubGGClient(), memory: memory), style: server.style)
            },
            keepScreenOn: { UIApplication.shared.isIdleTimerDisabled = $0 },
            allowance: allowance,
            photos: photos,
            makeSubscription: { [unowned self] in self.makeSubscriptionViewModel() },
            reviewPrompt: reviewPrompt
        )
    }

    /// Server answers, one file per style: a line in Gulf Arabic is not an answer for the standard one.
    private static func serverCache(_ style: ServerSettings.Style) -> TranslationCache {
        TranslationCache(fileURL: TranslationCache.defaultFileURL
            .deletingLastPathComponent().appending(path: "server-cache-\(style.rawValue).json"))
    }

    func makeTVSetupViewModel() -> TVSetupViewModel {
        TVSetupViewModel(link: tvLink, discovery: BonjourTVDiscovery(), settings: settings)
    }
    #endif

    func makeSettingsViewModel() -> SettingsViewModel {
        SettingsViewModel(
            store: settings,
            catalog: SystemLanguageCatalog(),
            readableLanguages: recognizer.readableLanguages,
            notifications: notifications,
            supportsScreenCapture: Self.supportsScreenCapture,
            clearCache: { [cache] in
                await cache.clear()
                #if REMOTE_PLAY
                for style in ServerSettings.Style.allCases { await Self.serverCache(style).clear() }
                #endif
            },
            makeCorrections: { [corrections] in CorrectionsViewModel(store: corrections) }
        )
    }
}
