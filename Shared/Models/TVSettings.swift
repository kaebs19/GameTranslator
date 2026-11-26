/// How the TV app draws translations. Sent to the TV on every connection and change.
nonisolated struct TVSettings: Equatable, Sendable {
    var style = TVWire.Style()
}
