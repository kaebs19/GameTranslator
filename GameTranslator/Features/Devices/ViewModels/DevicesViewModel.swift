import Foundation
import Observation

/// "My Devices": is this phone ready to translate, and what is connected.
@Observable
final class DevicesViewModel {
    enum CameraAccess: Equatable { case allowed, denied, notAsked }

    private(set) var languages = LanguageReadiness.unknown
    private(set) var isDownloading = false
    private(set) var camera = CameraAccess.notAsked
    private(set) var usesEnhanced = false
    #if REMOTE_PLAY
    private(set) var consoleName: String?
    private(set) var tvName: String?
    #endif

    let allowance: TranslationAllowance
    private let live: LiveViewModel
    private let settings: any SettingsStoring
    private let languagePreparing: any LanguagePreparing
    private let cameraAccess: () -> CameraAccess
    #if REMOTE_PLAY
    private let consoleNameNow: () -> String?
    private let tvNameNow: () -> String?
    #endif

    #if REMOTE_PLAY
    init(
        allowance: TranslationAllowance, live: LiveViewModel, settings: any SettingsStoring,
        languages: any LanguagePreparing, cameraAccess: @escaping () -> CameraAccess,
        consoleName: @escaping () -> String?, tvName: @escaping () -> String?
    ) {
        self.allowance = allowance
        self.live = live
        self.settings = settings
        languagePreparing = languages
        self.cameraAccess = cameraAccess
        consoleNameNow = consoleName
        tvNameNow = tvName
    }
    #else
    init(
        allowance: TranslationAllowance, live: LiveViewModel, settings: any SettingsStoring,
        languages: any LanguagePreparing, cameraAccess: @escaping () -> CameraAccess
    ) {
        self.allowance = allowance
        self.live = live
        self.settings = settings
        languagePreparing = languages
        self.cameraAccess = cameraAccess
    }
    #endif

    var isBroadcasting: Bool { live.isRunning }

    /// Everything a free or paid user needs for live translation today.
    var isReady: Bool { languages == .ready && camera != .denied && allowance.hasTime }

    /// When the tab shows: these change in Settings and the system.
    func refresh() async {
        let current = settings.load()
        usesEnhanced = current.server.isEnabled
        camera = cameraAccess()
        #if REMOTE_PLAY
        consoleName = consoleNameNow()
        tvName = tvNameNow()
        #endif
        languages = await languagePreparing.readiness(of: current.pair)
    }

    func downloadLanguages() async {
        guard languages == .downloadable, !isDownloading else { return }
        isDownloading = true
        defer { isDownloading = false }
        try? await languagePreparing.prepare(settings.load().pair)
        languages = await languagePreparing.readiness(of: settings.load().pair)
    }
}
