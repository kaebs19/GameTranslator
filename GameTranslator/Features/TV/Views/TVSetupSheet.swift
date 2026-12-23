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
    /// The TV chosen in the setup guide; changing it here changes it there.
    @AppStorage("setup.tv") private var tvChoice = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.large) {
                    if let tv = viewModel.link.paired {
                        PairedTVPanel(tv: tv, viewModel: viewModel)
                        LookPanel(viewModel: viewModel)
                    } else {
                        Picker(selection: Binding(get: { isLG }, set: { tvChoice = ($0 ? SetupTV.lg : .android).rawValue })) {
                            Text(.setupTvAndroid).tag(false)
                            Text(verbatim: "LG").tag(true)
                        } label: {
                            Text(.setupChooseTitle)
                        }
                        .pickerStyle(.segmented)
                        if isLG {
                            LGPairPanel(viewModel: viewModel)
                        } else {
                            install
                            pairPanel
                        }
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

    private var isLG: Bool { tvChoice == SetupTV.lg.rawValue }

    private var install: some View {
        Panel(title: .tvInstallTitle, note: .tvInstallNote) {
            VStack(alignment: .leading, spacing: AppSpacing.regular) {
                TVAppInstall()
                Divider().overlay(Color.appOutline)
                Text(.tvInstallAfter)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.appTextSecondary)
                StepList(steps: [.tvInstallStep4, .tvInstallStep5])
            }
            .padding(AppSpacing.regular)
        }
    }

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

/// The address typed into the TV's Downloader app; also shown in the Play guide.
struct DownloadAddress: View {
    var body: some View { TVAddress(address: "subgg.app/tv.apk") }
}

/// The page opened in an LG TV's browser.
struct LGPageAddress: View {
    var body: some View { TVAddress(address: "subgg.app/lg") }
}

/// An address to type on the TV, large enough to copy from across the room.
private struct TVAddress: View {
    let address: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(.tvInstallAddress)
                .font(.footnote)
                .foregroundStyle(Color.appTextSecondary)
            Text(verbatim: address)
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

/// LG: open the page on the TV, then type its 6 digits here.
private struct LGPairPanel: View {
    @Bindable var viewModel: TVSetupViewModel

    var body: some View {
        Panel(title: .tvLgTitle, note: .tvLgNote) {
            VStack(alignment: .leading, spacing: AppSpacing.regular) {
                LGPageAddress()
                StepList(steps: [.tvLgStep1, .tvLgStep2, .tvLgStep3])
                TVCodeField(code: $viewModel.code, submit: viewModel.submitLGCode)
                PairingStatus(pairing: viewModel.link.pairing, isLG: true)
                AppButton(.tvConnect, isWide: true, action: viewModel.submitLGCode)
                    .buttonStyle(.primary)
                    .disabled(viewModel.code.count != 6 || viewModel.link.pairing == .working)
            }
            .padding(AppSpacing.regular)
        }
    }
}

/// Six digits from the TV; submits by itself when they are complete.
private struct TVCodeField: View {
    @Binding var code: String
    let submit: () -> Void

    var body: some View {
        TextField(text: $code) { Text(verbatim: "000000") }
            .keyboardType(.numberPad)
            .textContentType(.oneTimeCode)
            .font(.system(size: 40, weight: .bold, design: .monospaced))
            .multilineTextAlignment(.center)
            .environment(\.layoutDirection, .leftToRight)
            .padding(AppSpacing.regular)
            .card()
            .onChange(of: code) { _, new in
                let digits = String(new.filter(\.isNumber).prefix(6))
                if digits != new {
                    code = digits
                } else if digits.count == 6 {
                    submit()
                }
            }
    }
}

/// Working, or why pairing failed.
private struct PairingStatus: View {
    let pairing: TVLink.Pairing
    var isLG = false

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
            Text(failure.message(isLG: isLG))
                .font(.subheadline)
                .foregroundStyle(Color.appWarning)
        }
    }
}

extension TVLink.Failure {
    func message(isLG: Bool) -> LocalizedStringResource {
        switch self {
        case .unreachable where isLG: .tvLgFailUnreachable
        case .refused where isLG: .tvLgFailRefused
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
            TVCodeField(code: $viewModel.code, submit: viewModel.submitCode)
                .focused($isFocused)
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
        Panel(title: .tvPairedTitle, note: tv.isLG ? .tvLgTestNote : .tvTestNote) {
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
            Text(failure.message(isLG: tv.isLG)).font(.footnote).foregroundStyle(Color.appWarning).lineLimit(2)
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
