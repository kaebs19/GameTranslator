import CoreGraphics

/// How the TV app draws translations. Sent to the TV on every connection and change.
nonisolated struct TVSettings: Equatable, Sendable {
    var style = TVWire.Style()
    var position = Position.original

    /// Where the Arabic goes. Worked out on the phone and sent as the line's box, so every TV understands it.
    enum Position: String, CaseIterable, Sendable {
        /// Over the English, covering it.
        case original
        case top
        case bottom

        /// - Parameter box: Where the English is, normalized in the game picture (top-left origin).
        func box(for box: CGRect?) -> CGRect? {
            switch self {
            case .original: box
            // Small on purpose: the TV grows it around the text, centered here.
            case .top: CGRect(x: 0.45, y: 0.06, width: 0.1, height: 0.08)
            case .bottom: CGRect(x: 0.45, y: 0.84, width: 0.1, height: 0.08)
            }
        }
    }
}
