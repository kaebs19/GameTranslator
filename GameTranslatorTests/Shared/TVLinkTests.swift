import CoreGraphics
import Foundation
import Testing
@testable import GameTranslator

struct TVWireTests {
    @Test func frameRoundTrips() throws {
        let message = TVWire.Message.show(
            generation: 7, lines: ["احتمِ!"], originals: ["Take cover!"], box: CGRect(x: 0.1, y: 0.8, width: 0.8, height: 0.1),
            isRTL: true
        )
        let frame = try TVWire.encode(message)
        let length = try TVWire.bodyLength(frame.prefix(4))
        #expect(length == frame.count - 4)
        let decoded = try TVWire.decode(frame.dropFirst(4))
        #expect(decoded == message)
        #expect(decoded.boxRect == CGRect(x: 0.1, y: 0.8, width: 0.8, height: 0.1))
    }

    @Test func leavesOutUnusedFields() throws {
        let body = try TVWire.encode(.clear(generation: 3)).dropFirst(4)
        let json = try #require(String(data: body, encoding: .utf8))
        #expect(json == #"{"g":3,"t":"clear"}"# || json == #"{"t":"clear","g":3}"#)
    }

    @Test func rejectsOversizedAndEmptyFrames() {
        #expect(throws: TVWire.FramingError.tooLarge) { try TVWire.bodyLength(Data([0, 1, 0, 0])) }
        #expect(throws: TVWire.FramingError.tooLarge) { try TVWire.bodyLength(Data([0, 0, 0, 0])) }
        #expect(throws: TVWire.FramingError.malformed) { try TVWire.decode(Data("not json".utf8)) }
    }

    /// Same vector as `CryptoTest.kt` on the TV: both sides must agree byte for byte.
    @Test func cryptoMatchesTVApp() {
        let nonce = Data((0..<16).map { UInt8($0) })
        let proof = TVCrypto.pairingProof(code: "123456", nonce: nonce, phoneID: "phone-1")
        let secret = TVCrypto.sharedSecret(code: "123456", nonce: nonce, phoneID: "phone-1")
        let auth = TVCrypto.authProof(secret: secret, nonce: nonce, phoneID: "phone-1")
        #expect(proof.base64EncodedString() == "JIUGK7E068enXfqkamK+FuiTvTB4yoFV6gMfCwBI5HI=")
        #expect(secret.count == 32)
        #expect(auth.base64EncodedString() == "5XCHw0C7lKJVvPi8CZFnnkq1+iYqgWVnqqMKKb+ZJr4=")
        #expect(TVCrypto.pairingProof(code: "123457", nonce: nonce, phoneID: "phone-1") != proof)
    }

    @Test func invitesParse() {
        let invite = TVPairingInvite(url: "gtsub://pair?h=192.168.1.20&p=47810&c=abcdefabcdef&n=Living%20room")
        #expect(invite == TVPairingInvite(host: "192.168.1.20", port: 47_810, code: "abcdefabcdef", name: "Living room"))
        #expect(TVPairingInvite(url: "gtsub://pair?h=192.168.1.20&c=12") == nil)
        #expect(TVPairingInvite(url: "https://example.com/pair?h=1&c=123456") == nil)
        #expect(TVPairingInvite(url: "gtsub://pair?c=123456")?.host == nil)
    }
}

/// A link that records what was sent and plays back TV events.
final class FakeTVLink: TVLinking, @unchecked Sendable {
    var sent: [TVWire.Message] = []
    var isStarted = false
    var onEvent: (@Sendable (TVConnection.Event) -> Void)?

    func start() { isStarted = true }
    func stop() { isStarted = false }
    func send(_ message: TVWire.Message) { sent.append(message) }
}

final class MemoryPairedTVStore: PairedTVStoring {
    var stored: (tv: PairedTV, secret: Data)?
    func load() -> (tv: PairedTV, secret: Data)? { stored }
    func save(_ tv: PairedTV, secret: Data) throws { stored = (tv, secret) }
    func update(_ tv: PairedTV) { stored?.tv = tv }
    func remove() { stored = nil }
}

@MainActor
struct TVLinkTests {
    private let store = MemoryPairedTVStore()
    private let fake = FakeTVLink()

    private func makeLink() -> TVLink {
        let fake = fake
        return TVLink(store: store, settings: InMemorySettingsStore(), channel: nil) { _, _, onEvent in
            fake.onEvent = onEvent
            return fake
        }
    }

    @Test func pairingSavesTVAndSecret() async throws {
        let link = makeLink()
        link.pair(scanned: "gtsub://pair?h=10.0.0.5&p=47810&c=0123456789abcdef&n=TV")
        #expect(link.pairing == .working)
        fake.onEvent?(.paired(tvID: "tv-1", name: "Living room", secret: Data([1, 2, 3])))
        #expect(try await eventually { link.isPaired })
        #expect(store.stored?.tv.host == "10.0.0.5")
        #expect(store.stored?.tv.name == "Living room")
        #expect(store.stored?.secret == Data([1, 2, 3]))
        #expect(link.pairing == .idle)
    }

    /// The test runs on the connection that paired: its answers must arrive too.
    @Test func testRightAfterPairingIsAnswered() async throws {
        let link = makeLink()
        link.pairLG(code: "123 456")
        fake.onEvent?(.paired(tvID: "room", name: "LG TV", secret: Data([1])))
        #expect(try await eventually { link.isPaired })
        #expect(store.stored?.tv.relayRoom == "room")
        link.sendTest(text: "مرحبًا")
        #expect(link.test == .sending)
        fake.onEvent?(.shown(generation: 1, milliseconds: 20))
        #expect(try await eventually { link.test == .shown })
        link.sendTest(text: "مرحبًا")
        fake.onEvent?(.failed(.unreachable))
        #expect(try await eventually { link.test == .failed(.unreachable) })
        #expect(link.isPaired && link.pairing == .idle)
    }

    @Test func wrongCodeIsReported() async throws {
        let link = makeLink()
        link.pair(DiscoveredTV(serviceName: "TV"), code: "123456")
        fake.onEvent?(.failed(.refused(.auth)))
        #expect(try await eventually { link.pairing == .failed(.refused) })
        #expect(!link.isPaired)
    }

    @Test func shortCodeIsRejectedBeforeConnecting() {
        let link = makeLink()
        link.pair(DiscoveredTV(serviceName: "TV"), code: "12")
        #expect(link.pairing == .failed(.invalidCode))
        #expect(!fake.isStarted)
    }

    @Test func cameraLinesGoToPairedTVOnly() throws {
        let link = makeLink()
        link.show([.init(original: "Go", translation: "اذهب")], target: .arabic)
        #expect(fake.sent.isEmpty)
        try store.save(PairedTV(id: "tv", name: "TV", host: "10.0.0.5", port: 47_810), secret: Data([9]))
        let paired = makeLink()
        paired.show([.init(original: "Go", translation: "اذهب")], target: .arabic)
        paired.show([.init(original: "Go", translation: "اذهب")], target: .arabic)
        #expect(fake.sent.filter { $0.t == .show }.count == 1)
        #expect(fake.sent.last?.lines == ["اذهب"])
        #expect(fake.sent.last?.rtl == true)
        paired.show([], target: .arabic)
        #expect(fake.sent.last?.t == .clear)
    }
}
