/// What can open over the home screen. One at a time.
enum HomeSheet: String, Identifiable {
    #if REMOTE_PLAY
    /// Home steps (Remote Play builds only), and the "?" guide.
    case console, tv, start, playGuide
    #endif
    /// From More.
    case image, live, controls
    /// The subscription offer, from anywhere, or when today's free time runs out.
    case subscription
    /// Translation history, from the history icon in the first tab's header.
    case history

    var id: String { rawValue }
}
