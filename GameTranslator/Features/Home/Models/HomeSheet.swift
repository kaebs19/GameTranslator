/// What can open over the home screen. One at a time.
enum HomeSheet: String, Identifiable {
    /// Home steps.
    case console, tv, start
    /// From More.
    case image, live, controls

    var id: String { rawValue }
}
