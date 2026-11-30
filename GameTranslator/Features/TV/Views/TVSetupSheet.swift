#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import SwiftUI
import Vision
import VisionKit

/// Step 2: install the TV app, pair by QR code or 6 digits, test over the game, choose the look.
struct TVSetupSheet: View {
    @Bindable var viewModel: TVSetupViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var scans = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.large) {
                    if let tv = viewModel.link.paired {
                        PairedTVPanel(tv: tv, viewModel: viewModel)
                        LookPanel(viewModel: viewModel)
                    } else {
                        install
                        pairPanel
                    }
                }
                .frame(maxWidth: AppSpacing.maxContentWidth)
                .padding(AppSpacing.regular)
                .frame(maxWidth: .infinity)
            }
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle(Text(.playTvTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    AppButton(.commonClose) { dismiss() }
                }
            }
            .sheet(isPresented: $scans) {
                QRScannerSheet { text in
                    scans = false
                    viewModel.scanned(text)
                }
            }
            .sheet(item: $viewModel.chosen) { tv in
                CodeEntrySheet(tv: tv, viewModel: viewModel)
                    .presentationDetents([.medium])
            }
            .onAppear(perform: viewModel.startLooking)
            .onDisappear(perform: viewModel.stopLooking)
            .onChange(of: viewModel.link.isPaired) { _, isPaired in
                if isPaired { viewModel.chosen = nil }
            }
        }
    }

    private var install: some View {
        Panel(title: .tvInstallTitle, note: .tvInstallNote) {
            VStack(alignment: .leading, spacing: AppSpacing.regular) {
                DownloadAddress()
                StepList(steps: [
                    .tvInstallStep1, .tvInstallStep2, .tvInstallStep3, .tvInstallStep4, .tvInstallStep5
                ])
                Text(.tvInstallUnknownSources)
                    .font(.footnote)
                    .foregroundStyle(Color.appTextSecondary)
                Link(destination: Self.guideURL) {
                    AppLabel(.tvInstallGuide, icon: "safari")
                }
                .font(.subheadline.weight(.semibold))
            }
            .padding(AppSpacing.regular)
        }
    }

    /// Opened only when tapped; the app itself makes no request.
    private static let guideURL = URL(string: "https://subgg.app/tv/")!

    private var pairPanel: some View {
        VStack(alignment: .leading, spacing: AppSpacing.medium) {
            Text(.tvPairTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.appTextSecondary)
                .padding(.horizontal, AppSpacing.small)
            if QRScannerSheet.isAvailable {
                AppButton(.tvScan, icon: "qrcode.viewfinder", isWide: true) { scans = true }
                    .buttonStyle(.primary)
            }
            VStack(spacing: 0) {
                if viewModel.found.isEmpty {
                    HStack(spacing: AppSpacing.medium) {
                        ProgressView()
                        Text(.tvSearching)
                            .font(.subheadline)
                            .foregroundStyle(Color.appTextSecondary)
                        Spacer()
                    }
                    .padding(AppSpacing.regular)
                } else {
                    ForEach(viewModel.found) { tv in
                        Button { viewModel.choose(tv) } label: {
                            PanelRow(icon: "tv", tint: .appAccent, title: .tvFoundName(tv.name)) {
                                PanelValue(text: Text(.tvEnterCode), style: .link)
                            }
                        }
                        .buttonStyle(.plain)
                        if tv != viewModel.found.last { PanelDivider() }
                    }
                }
            }
            .card()
            PairingStatus(pairing: viewModel.link.pairing)
        }
    }
}

/// The address to type in Downloader on the TV, large enough to copy from across the room.
/// The address typed into the TV's Downloader app; also shown in the Play guide.
struct DownloadAddress: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(.tvInstallAddress)
                .font(.footnote)
                .foregroundStyle(Color.appTextSecondary)
            Text(verbatim: "subgg.app/tv.apk")
                .font(.title2.weight(.bold).monospaced())
                .foregroundStyle(Color.appAccent)
                .textSelection(.enabled)
                .environment(\.layoutDirection, .leftToRight)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppSpacing.regular)
        .background(Color.appSurfaceRaised, in: .rect(cornerRadius: AppRadius.medium))
    }
}

/// Working, or why pairing failed.
private struct PairingStatus: View {
    let pairing: TVLink.Pairing

    var body: some View {
        switch pairing {
        case .idle:
            EmptyView()
        case .working:
            HStack(spacing: AppSpacing.small) {
                ProgressView()
                Text(.tvPairing)
            }
            .font(.subheadline)
            .foregroundStyle(Color.appTextSecondary)
        case .failed(let failure):
            Text(failure.message)
                .font(.subheadline)
                .foregroundStyle(Color.appWarning)
        }
    }
}

extension TVLink.Failure {
    var message: LocalizedStringResource {
        switch self {
        case .refused: .tvFailRefused
        case .locked: .tvFailLocked
        case .unreachable: .tvFailUnreachable
        case .invalidCode: .tvFailInvalidCode
        }
    }
}

private struct CodeEntrySheet: View {
    let tv: DiscoveredTV
    @Bindable var viewModel: TVSetupViewModel
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: AppSpacing.large) {
            Text(.tvCodePrompt(tv.name))
                .font(.headline)
                .multilineTextAlignment(.center)
            TextField(text: $viewModel.code) { Text(verbatim: "000000") }
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.system(size: 40, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
                .environment(\.layoutDirection, .leftToRight)
                .focused($isFocused)
                .padding(AppSpacing.regular)
                .card()
                .onChange(of: viewModel.code) { _, code in
                    let digits = String(code.filter(\.isNumber).prefix(6))
                    if digits != code { viewModel.code = digits }
                    if digits.count == 6 { viewModel.submitCode() }
                }
            PairingStatus(pairing: viewModel.link.pairing)
            AppButton(.tvConnect, isWide: true, action: viewModel.submitCode)
                .buttonStyle(.primary)
                .disabled(viewModel.code.count != 6 || viewModel.link.pairing == .working)
        }
        .padding(AppSpacing.large)
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationBackground(Color.appBackground)
        .onAppear { isFocused = true }
    }
}

/// The paired TV: test over the game, or remove it.
private struct PairedTVPanel: View {
    let tv: PairedTV
    let viewModel: TVSetupViewModel
    @State private var confirmsRemoval = false

    var body: some View {
        Panel(title: .tvPairedTitle, note: .tvTestNote) {
            PanelRow(icon: "tv.fill", tint: .appSuccess, title: .tvFoundName(tv.name)) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.appSuccess)
            }
            PanelDivider()
            Button {
                viewModel.sendTest(text: String(localized: .tvTestLine))
            } label: {
                PanelRow(icon: "text.bubble.fill", tint: .appAccent, title: .tvTest) { testState }
            }
            .buttonStyle(.plain)
            PanelDivider()
            Button { confirmsRemoval = true } label: {
                PanelRow(icon: "trash", tint: .appPink, title: .tvForget) { EmptyView() }
            }
            .buttonStyle(.plain)
        }
        .confirmationDialog(Text(.tvForgetQuestion), isPresented: $confirmsRemoval, titleVisibility: .visible) {
            AppButton(.tvForget, role: .destructive, action: viewModel.forget)
        }
    }

    @ViewBuilder private var testState: some View {
        switch viewModel.link.test {
        case .idle: EmptyView()
        case .sending: ProgressView()
        case .shown:
            Text(.tvTestShown).font(.footnote).foregroundStyle(Color.appSuccess)
        case .failed(let failure):
            Text(failure.message).font(.footnote).foregroundStyle(Color.appWarning).lineLimit(2)
        }
    }
}

/// Size, background and original text on the TV.
private struct LookPanel: View {
    let viewModel: TVSetupViewModel

    var body: some View {
        Panel(title: .tvLookTitle) {
            VStack(alignment: .leading, spacing: AppSpacing.small) {
                Text(.tvLookSize)
                    .font(.body.weight(.medium))
                Slider(
                    value: Binding(get: { viewModel.style.scale }, set: viewModel.setScale), in: 0.7...1.8, step: 0.1
                )
            }
            .padding(AppSpacing.regular)
            PanelDivider()
            PanelRow(icon: "rectangle.fill", tint: .appAccent, title: .tvLookMask) {
                Picker(selection: Binding(get: { viewModel.style.mask }, set: viewModel.setMask)) {
                    ForEach(TVWire.Style.Mask.allCases, id: \.self) { Text($0.title).tag($0) }
                } label: {
                    Text(.tvLookMask)
                }
                .labelsHidden()
            }
            PanelDivider()
            PanelRow(icon: "character.bubble", tint: .appAccent, title: .tvLookOriginal) {
                Toggle(isOn: Binding(get: { viewModel.style.showsOriginal }, set: viewModel.setShowsOriginal)) {
                    Text(.tvLookOriginal)
                }
                .labelsHidden()
            }
        }
    }
}

extension TVWire.Style.Mask {
    var title: LocalizedStringResource {
        switch self {
        case .fitted: .tvMaskFitted
        case .band: .tvMaskBand
        case .none: .tvMaskNone
        }
    }
}

/// Reads the QR code the TV app shows.
struct QRScannerSheet: View {
    let found: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    static var isAvailable: Bool { DataScannerViewController.isSupported }

    var body: some View {
        NavigationStack {
            QRScanner(found: found)
                .ignoresSafeArea()
                .navigationTitle(Text(.tvScan))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        AppButton(.commonClose) { dismiss() }
                    }
                }
        }
    }
}

private struct QRScanner: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced,
            isHighFrameRateTrackingEnabled: false, isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(found: found) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private let found: (String) -> Void
        private var isDone = false

        init(found: @escaping (String) -> Void) { self.found = found }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in items {
                guard !isDone, case .barcode(let code) = item, let text = code.payloadStringValue,
                      text.hasPrefix("\(TVPairingInvite.scheme)://") else { continue }
                isDone = true
                scanner.stopScanning()
                found(text)
            }
        }
    }
}

#endif
