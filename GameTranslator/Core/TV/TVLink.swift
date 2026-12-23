import CoreGraphics
import Foundation
import Observation

/// Where translations go besides this phone's screen.
protocol TVPresenting {
    func show(_ lines: [SharedTranslation.Line], target: AppLanguage)
}

/// The app's side of the TV: pairing, the connection test, the camera's lines, and what the broadcast reports.
/// While remote play runs, the broadcast extension holds its own connection; the TV keeps the newest phone.
@Observable
final class TVLink: TVPresenting {
    enum Pairing: Equatable {
        case idle, working
        case failed(Failure)
    }

    enum Failure: Equatable {
        /// Wrong code, or the TV no longer knows this phone.
        case refused
        /// Too many wrong codes on the TV; wait a minute.
        case locked
        case unreachable
        /// Not a code from the TV app.
        case invalidCode
    }

    enum Test: Equatable {
        case idle, sending, shown
        case failed(Failure)
    }

    typealias MakeConnection = (TVConnection.Endpoint, TVConnection.Mode, @escaping @Sendable (TVConnection.Event) -> Void)
        -> any TVLinking

    private(set) var paired: PairedTV?
    private(set) var pairing = Pairing.idle
    private(set) var test = Test.idle
    /// From the broadcast: TV state, current line and latency while remote play runs.
    private(set) var report: RemotePlayReport?

    private let store: any PairedTVStoring
    private let settings: any SettingsStoring
    private let channel: LiveChannel?
    private let makeConnection: MakeConnection
    @ObservationIgnored private var pairingConnection: (any TVLinking)?
    @ObservationIgnored private var pairingEndpoint: TVConnection.Endpoint?
    @ObservationIgnored private var connection: (any TVLinking)?
    @ObservationIgnored private var cameraGeneration = 0
    @ObservationIgnored private var cameraLines: [String] = []
    @ObservationIgnored private var observing: Task<Void, Never>?
    @ObservationIgnored private var clearingTest: Task<Void, Never>?

    init(
        store: any PairedTVStoring, settings: any SettingsStoring, channel: LiveChannel?,
        makeConnection: @escaping MakeConnection = TVLink.systemConnection
    ) {
        self.store = store
        self.settings = settings
        self.channel = channel
        self.makeConnection = makeConnection
        paired = store.load()?.tv
        report = channel?.report()
    }

    nonisolated static func systemConnection(
        _ endpoint: TVConnection.Endpoint, _ mode: TVConnection.Mode, _ onEvent: @escaping @Sendable (TVConnection.Event) -> Void
    ) -> any TVLinking {
        endpoint.connection(mode: mode, onEvent: onEvent)
    }

    var isPaired: Bool { paired != nil }

    // MARK: Pairing

    /// From the QR code on the TV.
    func pair(scanned text: String) {
        guard let invite = TVPairingInvite(url: text) else { return pairing = .failed(.invalidCode) }
        pair(TVConnection.Endpoint(host: invite.host, port: invite.port, serviceName: nil), code: invite.code, name: invite.name)
    }

    /// From the list of TVs found on the network, with the 6 digits the TV shows.
    func pair(_ tv: DiscoveredTV, code: String) {
        let digits = code.filter(\.isNumber)
        guard digits.count == 6 else { return pairing = .failed(.invalidCode) }
        pair(TVConnection.Endpoint(host: "", port: TVWire.port, serviceName: tv.serviceName), code: digits, name: tv.name)
    }

    /// With the 6 digits on the LG page.
    func pairLG(code: String) {
        let digits = code.filter(\.isNumber)
        guard digits.count == 6 else { return pairing = .failed(.invalidCode) }
        pair(.relay(), code: digits, name: nil)
    }

    private func pair(_ endpoint: TVConnection.Endpoint, code: String, name: String?) {
        pairingConnection?.stop()
        pairing = .working
        pairingEndpoint = endpoint
        let link = makeConnection(endpoint, .pair(code: code)) { [weak self] event in
            Task { @MainActor in
                guard let self else { return }
                // Once paired, this same connection carries the test and the camera's lines.
                guard self.pairingConnection != nil else {
                    self.handle(event)
                    // A pairing link does not reconnect by itself: the next line opens a normal one.
                    if case .failed = event { self.disconnect() }
                    return
                }
                switch event {
                case .resolved(let host, let port):
                    self.pairingEndpoint?.host = host
                    self.pairingEndpoint?.port = port
                case .paired(let id, let tvName, let secret):
                    let resolved = self.pairingEndpoint ?? endpoint
                    let tv = PairedTV(
                        id: id, name: tvName.isEmpty ? (name ?? "TV") : tvName,
                        host: resolved.host.isEmpty ? endpoint.host : resolved.host, port: resolved.port,
                        serviceName: endpoint.relayRoom == nil ? endpoint.serviceName ?? tvName : nil,
                        relayRoom: endpoint.relayRoom == nil ? nil : id
                    )
                    self.didPair(tv, secret: secret)
                case .failed(let failure):
                    self.pairingConnection?.stop()
                    self.pairingConnection = nil
                    self.pairing = .failed(Self.failure(failure))
                default:
                    break
                }
            }
        }
        pairingConnection = link
        link.start()
    }

    private func didPair(_ tv: PairedTV, secret: Data) {
        do {
            try store.save(tv, secret: secret)
            paired = tv
            pairing = .idle
            // Keep this connection: it is already authenticated, and the test uses it.
            connection?.stop()
            connection = pairingConnection
            pairingConnection = nil
            connection?.send(.style(settings.load().tv.style))
        } catch {
            pairingConnection?.stop()
            pairingConnection = nil
            pairing = .failed(.refused)
        }
    }

    func cancelPairing() {
        pairingConnection?.stop()
        pairingConnection = nil
        pairing = .idle
    }

    func forget() {
        disconnect()
        store.remove()
        paired = nil
        test = .idle
    }

    // MARK: Test

    /// Draws a sample line over the bottom of the TV for a few seconds.
    func sendTest(text: String) {
        guard ensureConnection() else { return test = .failed(.unreachable) }
        test = .sending
        cameraGeneration += 1
        let generation = cameraGeneration
        connection?.send(.style(settings.load().tv.style))
        connection?.send(.show(
            generation: generation, lines: [text], originals: ["If you can read this over the game, the TV is ready."],
            box: CGRect(x: 0.15, y: 0.8, width: 0.7, height: 0.1), isRTL: true
        ))
        clearingTest?.cancel()
        clearingTest = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard let self, !Task.isCancelled, self.cameraGeneration == generation else { return }
            self.connection?.send(.clear(generation: generation))
        }
    }

    /// The user changed how the TV draws.
    func styleDidChange() {
        connection?.send(.style(settings.load().tv.style))
    }

    // MARK: Camera

    func show(_ lines: [SharedTranslation.Line], target: AppLanguage) {
        let texts = lines.map(\.translation)
        guard texts != cameraLines else { return }
        cameraLines = texts
        guard isPaired else { return }
        if texts.isEmpty {
            connection?.send(.clear(generation: cameraGeneration))
            return
        }
        guard ensureConnection() else { return }
        cameraGeneration += 1
        connection?.send(.show(
            generation: cameraGeneration, lines: texts, originals: lines.map(\.original), box: nil,
            isRTL: LanguagePair(source: target.code, target: target.code).isTargetRightToLeft
        ))
    }

    /// The broadcast keeps its own link; the app's closes when it goes to the background.
    func appDidChange(isOpen: Bool) {
        if !isOpen { disconnect() }
    }

    private func ensureConnection() -> Bool {
        if connection != nil { return true }
        guard let (tv, secret) = store.load() else { return false }
        let link = makeConnection(
            tv.endpoint, .auth(secret: secret)
        ) { [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
        connection = link
        link.start()
        return true
    }

    private func handle(_ event: TVConnection.Event) {
        switch event {
        case .shown:
            if test == .sending { test = .shown }
        case .failed(let failure):
            if test == .sending { test = .failed(Self.failure(failure)) }
            if case .refused = failure { disconnect() }
        default:
            break
        }
    }

    private func disconnect() {
        clearingTest?.cancel()
        connection?.stop()
        connection = nil
        cameraLines = []
    }

    private static func failure(_ failure: TVConnection.Failure) -> Failure {
        switch failure {
        case .refused(.locked): .locked
        case .refused: .refused
        case .unreachable, .invalidReply: .unreachable
        }
    }

    // MARK: Broadcast report

    func startObserving() {
        guard observing == nil, let channel else { return }
        observing = Task { [weak self] in
            for await _ in DarwinNotification.stream(DarwinNotification.liveUpdate) {
                self?.report = channel.report()
            }
        }
    }
}
