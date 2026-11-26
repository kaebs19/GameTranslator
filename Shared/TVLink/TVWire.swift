import CoreGraphics
import Foundation

/// The phone ↔ TV protocol, version 1. Same format in `TVApps/android/.../Wire.kt`: change both together.
///
/// One persistent TCP connection per phone. Each frame is a 4-byte big-endian length, then UTF-8 JSON.
/// The TV speaks first (`hello` with a fresh nonce), the phone answers with `auth` (or `pair` once),
/// and after `ok` the phone sends `show` / `clear` / `style` / `ping`. Video never crosses this link.
nonisolated enum TVWire {
    static let version = 1
    static let port: UInt16 = 47_810
    /// Bonjour / NSD service type the TV app advertises.
    static let serviceType = "_gtsub._tcp"
    /// Anything bigger is not a subtitle; the connection is dropped.
    static let maximumFrame = 16 * 1024
    /// Both sides ping this often and give up after `silenceLimit` without hearing anything.
    static let pingInterval: TimeInterval = 2
    static let silenceLimit: TimeInterval = 7

    enum Kind: String, Codable, Sendable {
        // TV → phone
        case hello, ok, err, pong, shown
        // phone → TV
        case auth, pair, show, clear, style, ping
    }

    /// Why the TV refused.
    enum Refusal: String, Codable, Sendable {
        /// Wrong pairing code or unknown phone.
        case auth
        /// Too many wrong codes; try later.
        case locked
        case version
    }

    /// Where the TV draws, and how.
    struct Style: Codable, Equatable, Sendable {
        enum Mask: String, Codable, CaseIterable, Sendable {
            /// A dark box fitted to the original subtitle.
            case fitted
            /// A full-width band at the subtitle's height.
            case band
            /// Text with an outline only.
            case none
        }

        /// 1 is the TV app's normal size.
        var scale: Double = 1
        var mask = Mask.fitted
        /// 0…1. Only used with a mask.
        var maskOpacity: Double = 0.85
        var showsOriginal = false
    }

    /// One frame. Fields not used by a kind are left out of the JSON.
    struct Message: Codable, Equatable, Sendable {
        var t: Kind
        var v: Int?
        /// Phone or TV id.
        var id: String?
        var name: String?
        /// Base64, from the TV's `hello`.
        var nonce: String?
        /// Base64 HMAC proving the phone holds the secret (or the pairing code).
        var mac: String?
        var code: Refusal?
        /// Subtitle generation: every new subtitle gets a higher one; older results are never shown.
        var g: Int?
        /// Sequence of this connection; the TV ignores anything not newer than what it has.
        var s: Int?
        var lines: [String]?
        var originals: [String]?
        /// Normalized x, y, width, height of the original subtitle in the game picture (top-left origin).
        var box: [Double]?
        var rtl: Bool?
        var style: Style?
        /// Milliseconds since the phone's boot, echoed back in `pong` and `shown` to measure round trips.
        var ts: Int?

        init(_ kind: Kind) { t = kind }

        static func show(generation: Int, lines: [String], originals: [String]?, box: CGRect?, isRTL: Bool) -> Message {
            var message = Message(.show)
            message.g = generation
            message.lines = lines
            message.originals = originals
            message.box = box.map { [$0.minX, $0.minY, $0.width, $0.height].map(Self.rounded) }
            message.rtl = isRTL
            return message
        }

        static func clear(generation: Int) -> Message {
            var message = Message(.clear)
            message.g = generation
            return message
        }

        static func style(_ style: Style) -> Message {
            var message = Message(.style)
            message.style = style
            return message
        }

        var boxRect: CGRect? {
            guard let box, box.count == 4 else { return nil }
            return CGRect(x: box[0], y: box[1], width: box[2], height: box[3])
        }

        /// Four decimals is a tenth of a pixel on a 4K TV.
        private static func rounded(_ value: Double) -> Double { (value * 10_000).rounded() / 10_000 }
    }

    // MARK: Framing

    enum FramingError: Error, Equatable {
        case tooLarge, malformed
    }

    static func encode(_ message: Message) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let body = try encoder.encode(message)
        guard body.count <= maximumFrame else { throw FramingError.tooLarge }
        var length = UInt32(body.count).bigEndian
        return Data(bytes: &length, count: 4) + body
    }

    /// Length of the body announced by a 4-byte header.
    static func bodyLength(_ header: Data) throws -> Int {
        guard header.count == 4 else { throw FramingError.malformed }
        let length = header.reduce(0) { ($0 << 8) | Int($1) }
        guard length > 0, length <= maximumFrame else { throw FramingError.tooLarge }
        return length
    }

    static func decode(_ body: Data) throws -> Message {
        do { return try JSONDecoder().decode(Message.self, from: body) } catch { throw FramingError.malformed }
    }
}
