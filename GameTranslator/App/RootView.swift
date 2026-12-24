import SwiftUI

/// Tabs, and what may open over the home screen.
struct RootView: View {
    private enum AppTab: Hashable { case home, translate, devices, settings }

    /// Play first: live translation (and, in Remote Play builds, the PlayStation steps).
    private static let firstTab = AppTab.home

    private let dependencies: AppDependencies
    @State private var instant: InstantTranslateViewModel
    @State private var camera: CameraViewModel
    #if REMOTE_PLAY
    @State private var play: PlayHomeViewModel
    /// Kept across sheet openings and trips to Safari, so a half-done setup is not lost.
    @State private var consoleSetup: ConsoleSetupViewModel
    @State private var tvSetup: TVSetupViewModel
    @State private var stream: StreamViewModel
    #endif
    @State private var history: HistoryViewModel
    @State private var devices: DevicesViewModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection = RootView.firstTab
    @State private var sheet: HomeSheet?
    @State private var isFullScreen = false
    @State private var showsOnboarding = false
    @State private var showsCamera = false
    /// Never in the way of a result someone asked for with a shortcut.
    @State private var showsSplash: Bool
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        _instant = State(initialValue: dependencies.makeInstantTranslateViewModel())
        _camera = State(initialValue: dependencies.makeCameraViewModel())
        #if REMOTE_PLAY
        _play = State(initialValue: dependencies.makePlayHomeViewModel())
        _consoleSetup = State(initialValue: dependencies.makeConsoleSetupViewModel())
        _tvSetup = State(initialValue: dependencies.makeTVSetupViewModel())
        _stream = State(initialValue: dependencies.makeStreamViewModel())
        #endif
        _history = State(initialValue: dependencies.makeHistoryViewModel())
        _devices = State(initialValue: dependencies.makeDevicesViewModel())
        _showsSplash = State(initialValue: dependencies.router.request == nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            tabs
            if !isFullScreen {
                AppTabBar(items: Self.tabItems, selection: $selection)
                    .transition(.move(edge: .bottom))
            }
        }
        .background(Color.appBackground.ignoresSafeArea())
        .onChange(of: dependencies.router.request, initial: true) { _, _ in handleRouterRequest() }
        .sheet(item: $sheet, onDismiss: sheetDidClose) { sheet in
            // A navigation bar keeps the direction it was created with, so build a new one.
            sheetContent(sheet)
                .id(language)
                .interfaceLanguage(language)
        }
        .fullScreenCover(isPresented: $showsCamera) {
            CameraScreen(
                camera: camera, isActive: showsCamera && sheet == nil,
                isFullScreen: $isFullScreen,
                open: openFromCamera,
                useLatestScreenshot: { openFromCamera { translate(.latestScreenshot) } },
                translatePhoto: { load in openFromCamera { translatePhoto(load) } },
                close: { showsCamera = false }
            )
            // Over a live picture, the camera always uses the dark colors.
            .environment(\.colorScheme, .dark)
            .interfaceLanguage(language)
        }
        .fullScreenCover(isPresented: $showsOnboarding) {
            OnboardingView(interface: dependencies.interface) {
                hasSeenOnboarding = true
                showsOnboarding = false
                selection = RootView.firstTab
            }
            .interfaceLanguage(language)
        }
        .overlay {
            if showsSplash { SplashView().transition(.opacity) }
        }
        .interfaceLanguage(language)
        .task { await finishSplash() }
        .onOpenURL { url in
            switch url {
            case LiveActivityLink.url: dependencies.router.open(.live)
            case LiveActivityLink.screenshot: dependencies.router.open(.latestScreenshot)
            default: break
            }
        }
        .translationHost(dependencies.translationService)
        .onChange(of: dependencies.allowance.ranOut) { _, _ in offerSubscription() }
        .task {
            dependencies.subscriptions.start()
            live.startObserving()
            dependencies.tvLink.startObserving()
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            // Inactive still shows views: alerts and Control Center cause it.
            dependencies.tvLink.appDidChange(isOpen: phase != .background)
            if phase == .active { live.appDidBecomeActive() }
        }
    }

    private var language: InterfaceLanguage { dependencies.interface.selection }

    private static let tabItems: [AppTabBar<AppTab>.Item] = [
        .init(tab: .home, title: .tabPlay, icon: "gt.tab-home"),
        .init(tab: .translate, title: .tabInstant, icon: "gt.tab-instant"),
        .init(tab: .devices, title: .tabDevices, icon: "gt.tab-devices"),
        .init(tab: .settings, title: .settingsTitle, icon: "gt.tab-settings")
    ]

    /// Keeps each tab alive; the bar itself is ours.
    private var tabs: some View {
        TabView(selection: $selection) {
            Tab(value: AppTab.home) {
                PlayHomeScreen(viewModel: play, allowance: dependencies.allowance, open: { sheet = $0 })
                    .id(language)
                    .toolbar(.hidden, for: .tabBar)
            }
            Tab(value: AppTab.translate) {
                TranslateScreen(
                    allowance: dependencies.allowance, open: { sheet = $0 }, openCamera: { showsCamera = true },
                    useLatestScreenshot: { translate(.latestScreenshot) }, translatePhoto: translatePhoto
                )
                .id(language)
                .toolbar(.hidden, for: .tabBar)
            }
            Tab(value: AppTab.devices) {
                DevicesScreen(viewModel: devices, isActive: selection == .devices && sheet == nil, open: { sheet = $0 })
                    .id(language)
                    .toolbar(.hidden, for: .tabBar)
            }
            Tab(value: AppTab.settings) {
                SettingsScreen(
                    viewModel: dependencies.makeSettingsViewModel(),
                    makeCloudViewModel: dependencies.makeCloudSettingsViewModel,
                    interface: dependencies.interface,
                    allowance: dependencies.allowance, openSubscription: { sheet = .subscription },
                    showOnboarding: { showsOnboarding = true }
                )
                .id(language)
                .toolbar(.hidden, for: .tabBar)
            }
        }
        .onChange(of: selection) { old, _ in
            if old == .settings { settingsDidChange() }
        }
    }

    @ViewBuilder private func sheetContent(_ sheet: HomeSheet) -> some View {
        switch sheet {
        #if REMOTE_PLAY
        case .console:
            ConsoleSetupSheet(viewModel: consoleSetup)
        case .tv:
            TVSetupSheet(viewModel: tvSetup)
        case .start:
            StartSheet(viewModel: play, stream: stream)
        case .playGuide:
            SetupGuideSheet(isConsoleReady: play.isConsoleReady, isTVPaired: play.tv.isPaired, open: { self.sheet = $0 })
        #endif
        case .image:
            InstantTranslateScreen(
                viewModel: instant, makeResultViewModel: dependencies.makeTranslationResultViewModel
            )
        case .live:
            LiveScreen(viewModel: live)
        case .subscription:
            // On iPad the default form sheet cuts off the Subscribe button.
            SubscriptionSheet(viewModel: dependencies.makeSubscriptionViewModel())
                .presentationSizing(.page)
        case .history:
            HistoryScreen(viewModel: history, showsDone: true)
        case .controls:
            TranslationControlsSheet(
                viewModel: dependencies.makeSettingsViewModel(), interface: dependencies.interface
            )
        }
    }

    /// A sheet cannot show over the camera's full-screen cover, so the camera closes first.
    private func openFromCamera(_ next: HomeSheet) {
        openFromCamera { sheet = next }
    }

    private func openFromCamera(_ action: @escaping () -> Void) {
        showsCamera = false
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            action()
        }
    }

    private var live: LiveViewModel { dependencies.liveViewModel }

    /// Today's free time ran out (or was already gone): the camera closes first, since a sheet
    /// cannot show over its full-screen cover.
    private func offerSubscription() {
        if showsCamera { openFromCamera(.subscription) } else { sheet = .subscription }
    }


    private func sheetDidClose() {
        // Not when another sheet, perhaps a new image, took its place.
        if sheet == nil { instant.reset() }
        #if REMOTE_PLAY
        play.consoleDidChange()
        #endif
        settingsDidChange()
    }

    private func settingsDidChange() {
        camera.settingsDidChange()
        live.settingsDidClose()
    }

    private func translate(_ request: AppRouter.Request) {
        instant.handle(request)
        sheet = .image
    }

    private func translatePhoto(_ loadData: @escaping () async throws -> Data?) {
        instant.translate(loadData)
        sheet = .image
    }

    // MARK: Launch

    private func finishSplash() async {
        if showsSplash {
            try? await Task.sleep(for: SplashView.duration)
            hideSplash()
        }
        showFirstOnboarding()
    }

    private func hideSplash() {
        withAnimation(.easeOut(duration: 0.3)) { showsSplash = false }
    }

    private func showFirstOnboarding() {
        guard !hasSeenOnboarding, dependencies.router.request == nil, sheet == nil else { return }
        showsOnboarding = true
    }

    private func handleRouterRequest() {
        guard let request = dependencies.router.takeRequest() else { return }
        hideSplash()
        isFullScreen = false
        showsCamera = false
        switch request {
        case .live: sheet = .live
        case .latestScreenshot, .image: translate(request)
        }
    }
}
