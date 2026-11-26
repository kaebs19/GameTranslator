import SwiftUI

/// Tabs, and what may open over the home screen.
struct RootView: View {
    private enum AppTab: Hashable { case home, more, history, settings }

    private let dependencies: AppDependencies
    @State private var instant: InstantTranslateViewModel
    @State private var camera: CameraViewModel
    @State private var play: PlayHomeViewModel
    @State private var history: HistoryViewModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection = AppTab.home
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
        _play = State(initialValue: dependencies.makePlayHomeViewModel())
        _history = State(initialValue: dependencies.makeHistoryViewModel())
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
            .interfaceLanguage(language)
        }
        .fullScreenCover(isPresented: $showsOnboarding) {
            OnboardingView { setup in
                hasSeenOnboarding = true
                showsOnboarding = false
                start(setup)
            }
            .interfaceLanguage(language)
        }
        .overlay {
            if showsSplash { SplashView().transition(.opacity) }
        }
        .interfaceLanguage(language)
        .task { await finishSplash() }
        .onOpenURL { if $0 == LiveActivityLink.url { dependencies.router.open(.live) } }
        .translationHost(dependencies.translationService)
        .task {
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
        .init(tab: .home, title: .tabPlay, icon: "gamecontroller.fill"),
        .init(tab: .more, title: .tabMore, icon: "square.grid.2x2.fill"),
        .init(tab: .history, title: .historyTitle, icon: "clock.arrow.circlepath"),
        .init(tab: .settings, title: .settingsTitle, icon: "gearshape.fill")
    ]

    /// Keeps each tab alive; the bar itself is ours.
    private var tabs: some View {
        TabView(selection: $selection) {
            Tab(value: AppTab.home) {
                PlayHomeScreen(viewModel: play, open: { sheet = $0 })
                    .id(language)
                    .toolbar(.hidden, for: .tabBar)
            }
            Tab(value: AppTab.more) {
                MoreScreen(
                    openCamera: { showsCamera = true }, open: { sheet = $0 },
                    useLatestScreenshot: { translate(.latestScreenshot) }, translatePhoto: translatePhoto
                )
                .id(language)
                .toolbar(.hidden, for: .tabBar)
            }
            Tab(value: AppTab.history) {
                HistoryScreen(viewModel: history, showsDone: false)
                    .id(language)
                    .toolbar(.hidden, for: .tabBar)
            }
            Tab(value: AppTab.settings) {
                SettingsScreen(
                    viewModel: dependencies.makeSettingsViewModel(),
                    makeCloudViewModel: dependencies.makeCloudSettingsViewModel,
                    interface: dependencies.interface,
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
        case .console:
            ConsoleGuideSheet(isReady: play.isConsoleReady, setReady: play.setConsoleReady)
        case .tv:
            TVSetupSheet(viewModel: dependencies.makeTVSetupViewModel())
        case .start:
            StartSheet(viewModel: play)
        case .image:
            InstantTranslateScreen(
                viewModel: instant, makeResultViewModel: dependencies.makeTranslationResultViewModel
            )
        case .live:
            LiveScreen(viewModel: live)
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


    private func sheetDidClose() {
        // Not when another sheet, perhaps a new image, took its place.
        if sheet == nil { instant.reset() }
        settingsDidChange()
    }

    private func settingsDidChange() {
        camera.settingsDidChange()
        live.settingsDidClose()
    }

    /// Takes the user where their answer to "where do you play?" leads.
    private func start(_ setup: PlaySetup?) {
        switch setup {
        case .tvOverlay, nil:
            selection = .home
        case .phoneGame:
            selection = .more
            sheet = .live
        case .camera:
            selection = .more
            showsCamera = true
        }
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
