import CChiaki
import Foundation
import Testing
@testable import GameTranslator

struct ConsoleDiscoveryTests {
    @Test func readsReadyPS5() {
        let reply = "HTTP/1.1 200 Ok\nhost-id:ABCDEF012345\nhost-type:PS5\nhost-name:PS5-983\nhost-request-port:997\ndevice-discovery-protocol-version:00030010\nsystem-version:14230000\n"
        let console = ConsoleDiscovery.parse(Data(reply.utf8), from: "10.0.0.9")
        #expect(console == DiscoveredConsole(
            id: "ABCDEF012345", name: "PS5-983", address: "10.0.0.9", isPS5: true, state: .ready,
            systemVersion: "14230000", runningApp: nil
        ))
    }

    @Test func readsRestMode() {
        let reply = "HTTP/1.1 620 Server Standby\nhost-id:1\nhost-type:PS4\nhost-name:Living\n"
        #expect(ConsoleDiscovery.parse(Data(reply.utf8), from: "10.0.0.2")?.state == .standby)
    }

    @Test func ignoresOtherReplies() {
        #expect(ConsoleDiscovery.parse(Data("HTTP/1.1 404 Nope\nhost-id:1\n".utf8), from: "x") == nil)
        #expect(ConsoleDiscovery.parse(Data("HTTP/1.1 200 Ok\nhost-name:no id\n".utf8), from: "x") == nil)
        #expect(ConsoleDiscovery.parse(Data("garbage".utf8), from: "x") == nil)
    }

    @Test func searchPacketMatchesProtocol() {
        #expect(String(decoding: ConsoleDiscovery.searchPacket(ps5: true), as: UTF8.self)
            == "SRCH * HTTP/1.1\ndevice-discovery-protocol-version:00030010\n")
    }

    @Test func subnetHostsSkipOwnAddress() {
        let ip: UInt32 = 0x0A00_0005 // 10.0.0.5
        let hosts = ConsoleDiscovery.hosts(ip: ip, mask: 0xFFFF_FF00)
        #expect(hosts.count == 253)
        #expect(hosts.first == "10.0.0.1" && hosts.last == "10.0.0.254")
        #expect(!hosts.contains("10.0.0.5"))
        // Big networks are cut to the phone's own /22.
        #expect(ConsoleDiscovery.hosts(ip: ip, mask: 0xFFFF_0000).count == 1021)
    }
}

struct PSNAccountTests {
    @Test func readsCodeFromRedirect() {
        let url = URL(string: "https://remoteplay.dl.playstation.net/remoteplay/redirect?code=X2P2qV&cid=abc")!
        #expect(PSNAccount.code(fromRedirect: url) == "X2P2qV")
        #expect(PSNAccount.code(fromRedirect: URL(string: "https://my.account.sony.com/?code=1")!) == nil)
        #expect(PSNAccount.code(fromPasted: "  https://remoteplay.dl.playstation.net/remoteplay/redirect?code=AB\n") == "AB")
        #expect(PSNAccount.code(fromPasted: "hello") == nil)
    }

    @Test func accountIDIsLittleEndian() {
        #expect(PSNAccount.accountID(fromUserID: "1") == Data([1, 0, 0, 0, 0, 0, 0, 0]))
        #expect(PSNAccount.accountID(fromUserID: "258")?.base64EncodedString() == Data([2, 1, 0, 0, 0, 0, 0, 0]).base64EncodedString())
        #expect(PSNAccount.accountID(fromUserID: "not a number") == nil)
    }

    @Test func signInAddressUsesRedirect() {
        let url = PSNAccount.signInURL.absoluteString
        #expect(url.hasPrefix("https://auth.api.sonyentertainmentnetwork.com/2.0/oauth/authorize"))
        #expect(url.contains("redirect_uri=https://remoteplay.dl.playstation.net/remoteplay/redirect"))
    }
}

struct ChiakiLibraryTests {
    @Test func libraryStarts() {
        #expect(ChiakiLibrary.isReady)
    }

    @Test func swiftSeesTheSameStructSizesAsTheLibrary() {
        #expect(MemoryLayout<ChiakiSession>.size == gt_chiaki_session_size())
        #expect(MemoryLayout<ChiakiRegist>.size == gt_chiaki_regist_size())
        #expect(MemoryLayout<ChiakiLog>.size == gt_chiaki_log_size())
        #expect(MemoryLayout<ChiakiConnectInfo>.size == gt_chiaki_connect_info_size())
        #expect(ConsoleRegistration.target(isPS5: true, systemVersion: "14230000") == CHIAKI_TARGET_PS5_1)
    }
}

struct ConsoleWakeTests {
    @Test func credentialIsRegistKeyAsHex() {
        var key = Data("1a2b3c4d".utf8)
        key.append(contentsOf: [UInt8](repeating: 0, count: 8))
        #expect(ConsoleDiscovery.wakeCredential(registKey: key) == 0x1a2b3c4d)
        #expect(ConsoleDiscovery.wakeCredential(registKey: Data("not hex!".utf8)) == nil)
        #expect(ConsoleDiscovery.wakeCredential(registKey: Data(count: 16)) == nil)
    }

    @Test func wakePacketMatchesProtocol() {
        let text = String(decoding: ConsoleDiscovery.wakePacket(credential: 439_041_101, ps5: true), as: UTF8.self)
        #expect(text.hasPrefix("WAKEUP * HTTP/1.1\nclient-type:vr\nauth-type:R\nmodel:w\napp-type:r\n"))
        #expect(text.contains("user-credential:439041101\n"))
        #expect(text.hasSuffix("device-discovery-protocol-version:00030010\n"))
    }
}
