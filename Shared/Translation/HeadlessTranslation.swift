import Translation

/// Translation without a view (iOS 26+). Cannot download languages, so they must be installed already.
/// Works in the app in the background and, unverified on a device so far, in the broadcast extension:
/// the work itself runs in a system process, not in the caller's memory.
@available(iOS 26, *)
nonisolated enum HeadlessTranslation {
    enum Failure: Error {
        /// The languages are not downloaded; only the app can ask for that.
        case notInstalled
    }

    @concurrent
    static func translate(_ texts: [String], pair: LanguagePair) async throws -> [String: String] {
        let session = TranslationSession(installedSource: pair.sourceLanguage, target: pair.targetLanguage)
        guard await session.isReady else { throw Failure.notInstalled }
        return try await session.translateAll(texts)
    }
}
