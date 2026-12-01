#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import SwiftUI
import WebKit

/// Step 1: connect this phone to the PlayStation directly, without the official remote-play app.
struct ConsoleSetupSheet: View {
    @Bindable var viewModel: ConsoleSetupViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showsSignIn = false
    @State private var showsProblems = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.large) {
                    switch viewModel.stage {
                    case .done: donePanel
                    case .finding: findPanel
                    case .signingIn: signInPanel
                    case .pin, .linking: pinPanel
                    }
                    if let failure = viewModel.failure {
                        Text(failure.message)
                            .font(.subheadline)
                            .foregroundStyle(Color.appWarning)
                        Button { showsProblems = true } label: {
                            AppLabel(.problemsShow, icon: "wrench.and.screwdriver")
                        }
                        .font(.subheadline.weight(.semibold))
                        .tint(Color.appAccent)
                    }
                }
                .frame(maxWidth: AppSpacing.maxContentWidth)
                .padding(AppSpacing.regular)
                .frame(maxWidth: .infinity)
            }
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle(Text(.playConsoleTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    AppButton(.commonClose) { dismiss() }
                }
            }
            .task { if viewModel.stage == .finding, viewModel.consoles.isEmpty { await viewModel.find() } }
            .sheet(isPresented: $showsProblems) {
                CommonProblemsScreen(isSheet: true, opening: viewModel.failure?.problem)
            }
            .sheet(isPresented: $showsSignIn) {
                PSNSignInSheet { code in
                    showsSignIn = false
                    Task { await viewModel.signedIn(code: code) }
                }
            }
        }
    }

    // MARK: Find

    private var findPanel: some View {
        VStack(alignment: .leading, spacing: AppSpacing.large) {
            Panel(title: .consoleBeforeTitle) {
                StepList(steps: [.consoleStepEnable, .consoleStepSameNetwork])
                    .padding(AppSpacing.regular)
            }
            VStack(alignment: .leading, spacing: AppSpacing.medium) {
                Text(.consoleFoundTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.appTextSecondary)
                VStack(spacing: 0) {
                    if viewModel.consoles.isEmpty {
                        HStack(spacing: AppSpacing.medium) {
                            if viewModel.isSearching { ProgressView() }
                            Text(viewModel.isSearching ? .consoleSearching : .consoleNoneFound)
                                .font(.subheadline)
                                .foregroundStyle(Color.appTextSecondary)
                            Spacer()
                        }
                        .padding(AppSpacing.regular)
                    }
                    ForEach(viewModel.consoles) { console in
                        Button { viewModel.choose(console) } label: {
                            PanelRow(icon: "gamecontroller.fill", tint: .appAccent, title: .consoleRow(console.name)) {
                                PanelValue(text: Text(console.state == .ready ? .consoleStateOn : .consoleStateRest), style: .link)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .card()
                HStack(spacing: AppSpacing.small) {
                    TextField(text: $viewModel.manualAddress) { Text(.consoleAddressPlaceholder) }
                        .keyboardType(.decimalPad)
                        .environment(\.layoutDirection, .leftToRight)
                        .padding(AppSpacing.medium)
                        .card()
                    AppButton(.consoleSearchAgain, icon: "arrow.clockwise") { Task { await viewModel.find() } }
                        .buttonStyle(.secondary)
                        .fixedSize()
                        .disabled(viewModel.isSearching)
                }
            }
        }
    }

    // MARK: Sign in

    private var signInPanel: some View {
        VStack(alignment: .leading, spacing: AppSpacing.large) {
            HeroHeader(icon: "person.crop.circle.badge.checkmark", message: .consoleSignInIntro)
                .frame(maxWidth: .infinity)
            Text(.consoleSignInNote)
                .font(.subheadline)
                .foregroundStyle(Color.appTextSecondary)
            // Sony refuses sign-in from the simulator; there only the pasted link works.
            #if !targetEnvironment(simulator)
            AppButton(.consoleSignIn, icon: "person.fill", isWide: true) { showsSignIn = true }
                .buttonStyle(.primary)
            #endif
            SafariSignInPanel(viewModel: viewModel)
        }
    }

    // MARK: PIN

    private var pinPanel: some View {
        VStack(alignment: .leading, spacing: AppSpacing.large) {
            Panel(title: .consolePinTitle) {
                StepList(steps: [.consolePinStep1, .consolePinStep2])
                    .padding(AppSpacing.regular)
            }
            TextField(text: Binding(get: { viewModel.pin }, set: viewModel.setPIN)) { Text(verbatim: "00000000") }
                .keyboardType(.numberPad)
                .font(.system(size: 34, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
                .environment(\.layoutDirection, .leftToRight)
                .padding(AppSpacing.regular)
                .card()
            if viewModel.stage == .linking {
                HStack(spacing: AppSpacing.small) {
                    ProgressView()
                    Text(.consoleLinking)
                }
                .foregroundStyle(Color.appTextSecondary)
            }
            AppButton(.consoleLink, isWide: true) { Task { await viewModel.linkConsole() } }
                .buttonStyle(.primary)
                .disabled(!viewModel.canLink)
        }
    }

    // MARK: Done

    @ViewBuilder private var donePanel: some View {
        if let console = viewModel.registered {
            Panel(title: .consoleLinkedTitle, note: .consoleLinkedNote) {
                PanelRow(icon: "checkmark.circle.fill", tint: .appSuccess, title: .consoleRow(console.name)) {
                    Text(verbatim: console.address)
                        .font(.footnote.monospaced())
                        .foregroundStyle(Color.appTextSecondary)
                }
                PanelDivider()
                Button(action: viewModel.forget) {
                    PanelRow(icon: "trash", tint: .appPink, title: .consoleForget) { EmptyView() }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// If Sony refuses the in-app page: sign in in Safari, then paste the address of the page it ends on.
private struct SafariSignInPanel: View {
    let viewModel: ConsoleSetupViewModel
    @State private var link = ""

    private func use(_ text: String) {
        guard let code = PSNAccount.code(fromPasted: text) else { return }
        Task { await viewModel.signedIn(code: code) }
    }

    var body: some View {
        Panel(title: .consoleSafariTitle) {
            VStack(alignment: .leading, spacing: AppSpacing.medium) {
                StepList(steps: [.consoleSafariStep1, .consoleSafariStep2, .consoleSafariStep3])
                Link(destination: PSNAccount.signInURL) {
                    AppLabel(.consoleSafariOpen, icon: "safari")
                }
                .font(.subheadline.weight(.semibold))
                // The system paste button needs no permission prompt; a valid link continues at once.
                PasteButton(payloadType: String.self) { texts in
                    guard let text = texts.first else { return }
                    link = text
                    use(text)
                }
                .labelStyle(.titleAndIcon)
                .buttonBorderShape(.capsule)
                .tint(.appAccent)
                .frame(maxWidth: .infinity)
                if !link.isEmpty, PSNAccount.code(fromPasted: link) == nil {
                    Text(.consoleSafariWrongLink)
                        .font(.footnote)
                        .foregroundStyle(Color.appWarning)
                }
            }
            .padding(AppSpacing.regular)
        }
    }
}

extension ConsoleSetupViewModel.Failure {
    /// The fix opened first in Common Problems.
    var problem: CommonProblem {
        switch self {
        case .notFound: .consoleNotFound
        case .signIn: .signIn
        case .pin: .linkCode
        case .unavailable: .cannotConnect
        }
    }

    var message: LocalizedStringResource {
        switch self {
        case .notFound: .consoleFailNotFound
        case .signIn: .consoleFailSignIn
        case .pin: .consoleFailPin
        case .unavailable: .consoleFailUnavailable
        }
    }
}

/// Sony's own sign-in page. Nothing typed here reaches the app; only the one-time code on the redirect does.
private struct PSNSignInSheet: View {
    let signedIn: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            PSNSignInWebView(signedIn: signedIn, isLoading: $isLoading)
                .ignoresSafeArea(edges: .bottom)
                .overlay {
                    if isLoading {
                        ProgressView()
                            .controlSize(.large)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.appBackground)
                    }
                }
                .navigationTitle(Text(.consoleSignIn))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        AppButton(.commonClose) { dismiss() }
                    }
                }
        }
    }
}

private struct PSNSignInWebView: UIViewRepresentable {
    let signedIn: (String) -> Void
    @Binding var isLoading: Bool

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // Nothing from the sign-in stays on the phone afterwards.
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        // Sony's sign-in refuses pages that do not look like a full browser.
        view.customUserAgent = PSNAccount.browserUserAgent
        view.navigationDelegate = context.coordinator
        view.load(URLRequest(url: PSNAccount.signInURL))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(signedIn: signedIn, isLoading: $isLoading) }

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let signedIn: (String) -> Void
        private let isLoading: Binding<Bool>
        private var isDone = false

        init(signedIn: @escaping (String) -> Void, isLoading: Binding<Bool>) {
            self.signedIn = signedIn
            self.isLoading = isLoading
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoading.wrappedValue = false
        }

        func webView(
            _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
            decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = action.request.url, let code = PSNAccount.code(fromRedirect: url) else {
                return decisionHandler(.allow)
            }
            decisionHandler(.cancel)
            guard !isDone else { return }
            isDone = true
            signedIn(code)
        }
    }
}

#endif
