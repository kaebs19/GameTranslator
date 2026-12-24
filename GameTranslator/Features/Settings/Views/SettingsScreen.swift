import SwiftUI

struct SettingsScreen: View {
    @State private var viewModel: SettingsViewModel
    private let makeCloudViewModel: () -> CloudSettingsViewModel
    private let interface: InterfaceLanguageModel
    private let showOnboarding: () -> Void
    private let allowance: TranslationAllowance
    private let openSubscription: () -> Void

    init(
        viewModel: SettingsViewModel, makeCloudViewModel: @escaping () -> CloudSettingsViewModel,
        interface: InterfaceLanguageModel, allowance: TranslationAllowance,
        openSubscription: @escaping () -> Void, showOnboarding: @escaping () -> Void
    ) {
        self.allowance = allowance
        self.openSubscription = openSubscription
        _viewModel = State(initialValue: viewModel)
        self.makeCloudViewModel = makeCloudViewModel
        self.interface = interface
        self.showOnboarding = showOnboarding
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SubscriptionBanner(allowance: allowance, open: openSubscription)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                Group {
                    languagesSection
                    boxSection
                    liveSection
                    if viewModel.supportsScreenCapture { captureSection }
                    serverSection
                    cloudSection
                    cacheSection
                    aboutSection
                }
                .listRowBackground(Color.appSurface)
            }
            .navigationTitle(Text(.settingsTitle))
            .navigationBarTitleDisplayMode(.inline)
            .errorAlert($viewModel.error)
            .appScreenBackground()
        }
        // The camera's controls change the same settings.
        .onAppear(perform: viewModel.reload)
    }

    private var languagesSection: some View {
        Section {
            LanguagePicker(
                title: .settingsSource, choices: viewModel.sourceChoices, selection: $viewModel.settings.source
            )
            LanguagePicker(
                title: .settingsTarget, choices: viewModel.targetChoices, selection: $viewModel.settings.target
            )
            NavigationLink {
                LanguagesView(viewModel: viewModel)
            } label: {
                AppLabel(.settingsAddLanguage, icon: "plus")
            }
            NavigationLink {
                InterfaceLanguageView(model: interface)
            } label: {
                LabeledContent {
                    Text(interface.selection.title)
                } label: {
                    AppLabel(.interfaceTitle, icon: "globe")
                }
            }
        } header: {
            Text(.settingsLanguages)
        } footer: {
            Text(.settingsLanguagesFooter)
        }
    }

    private var boxSection: some View {
        Section {
            BoxPresetBar()
        } header: {
            Text(.controlsBox)
        } footer: {
            Text(.controlsBoxNote)
        }
    }

    private var serverSection: some View {
        Section {
            Toggle(isOn: $viewModel.settings.server.isEnabled) { Text(.serverToggle) }
            if viewModel.settings.server.isEnabled {
                Picker(selection: $viewModel.settings.server.style) {
                    Text(.serverStyleStandard).tag(ServerSettings.Style.standard)
                    Text(.serverStyleGulf).tag(ServerSettings.Style.gulf)
                } label: {
                    Text(.serverStyle)
                }
                #if REMOTE_PLAY
                Toggle(isOn: refinesGames) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(.serverGames)
                        Text(.serverGamesDetail)
                            .font(.footnote)
                            .foregroundStyle(Color.appTextSecondary)
                    }
                }
                #endif
            }
        } header: {
            Text(.serverTitle)
        } footer: {
            Text(.serverFooter)
        }
    }

    /// Pro only: without the subscription, turning it on opens the offer instead.
    private var refinesGames: Binding<Bool> {
        Binding {
            allowance.isSubscribed && viewModel.settings.server.refinesGames
        } set: { isOn in
            guard allowance.isSubscribed || !isOn else { return openSubscription() }
            viewModel.settings.server.refinesGames = isOn
        }
    }

    private var cloudSection: some View {
        Section {
            NavigationLink {
                CloudSettingsView(viewModel: makeCloudViewModel(), onChange: viewModel.reload)
            } label: {
                LabeledContent {
                    Text(viewModel.settings.usesCloudTranslation ? .commonOn : .commonOff)
                } label: {
                    Text(.cloudTitle)
                }
            }
        } footer: {
            Text(.settingsCloudFooter)
        }
    }

    private var aboutSection: some View {
        Section {
            NavigationLink {
                PrivacyPolicyView()
            } label: {
                AppLabel(.privacyTitle, icon: "hand.raised")
            }
            ShareAppLink()
            SupportLinks()
            #if REMOTE_PLAY
            NavigationLink {
                CommonProblemsScreen()
            } label: {
                AppLabel(.problemsTitle, icon: "wrench.and.screwdriver")
            }
            #endif
            AppButton(.settingsShowOnboarding, icon: "questionmark.circle") {
                showOnboarding()
            }
            Link(destination: Self.sourceCode) {
                AppLabel(.settingsSourceCode, icon: "chevron.left.forwardslash.chevron.right")
            }
        } footer: {
            Text(.settingsSourceCodeFooter)
        }
    }

    /// AGPL-3.0 (chiaki-ng) requires offering the full source to everyone who gets the app.
    private static let sourceCode = URL(string: "https://github.com/kaebs19/GameTranslator")!

    private var liveSection: some View {
        Section {
            Toggle(isOn: $viewModel.settings.live.showsLiveActivity) { Text(.settingsLiveActivity) }
            Toggle(isOn: notificationsBinding) { Text(.settingsNotifications) }
            Stepper(value: $viewModel.settings.live.lineCount, in: LiveSettings.lineCountRange) {
                Text(.settingsLineCount(viewModel.settings.live.lineCount))
            }
        } header: {
            Text(.settingsLive)
        } footer: {
            Text(.settingsLiveFooter)
        }
    }

    private var captureSection: some View {
        Section {
            Toggle(isOn: $viewModel.settings.live.usesScreenCapture) { Text(.settingsScreenCapture) }
        } footer: {
            Text(.settingsScreenCaptureFooter)
        }
    }

    private var notificationsBinding: Binding<Bool> {
        Binding {
            viewModel.settings.live.sendsNotifications
        } set: { isOn in
            Task { await viewModel.setNotifications(isOn) }
        }
    }

    private var cacheSection: some View {
        Section {
            NavigationLink {
                CorrectionsScreen(viewModel: viewModel.makeCorrections())
            } label: {
                AppLabel(.correctionsTitle, icon: "character.book.closed")
            }
            AppButton(viewModel.isCacheCleared ? .settingsCacheCleared : .settingsClearCache, role: .destructive) {
                Task { await viewModel.clearCache() }
            }
            .disabled(viewModel.isCacheCleared)
        } footer: {
            Text(.settingsCacheFooter)
        }
    }
}
