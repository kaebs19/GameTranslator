import Observation
import UIKit

@Observable
final class TranslationResultViewModel {
    enum SaveState { case ready, saving, saved }

    let result: TranslationResult
    private(set) var saveState = SaveState.ready
    var saveError: AppError?
    /// Rows the user corrected here, shown at once in the list; the picture keeps the first translation.
    private(set) var corrected: [TranslationResult.Row.ID: String] = [:]
    private let photos: any PhotoLibraryProviding
    private let corrections: CorrectionStore?

    init(result: TranslationResult, photos: any PhotoLibraryProviding, corrections: CorrectionStore? = nil) {
        self.result = result
        self.photos = photos
        self.corrections = corrections
    }

    var canCorrect: Bool { corrections != nil }

    func translation(of row: TranslationResult.Row) -> String? {
        corrected[row.id] ?? row.translation
    }

    /// Saved to the user's glossary, so the same text is translated this way everywhere from now on.
    func correct(_ row: TranslationResult.Row, with translation: String) async {
        guard let corrections else { return }
        let trimmed = translation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != self.translation(of: row) else { return }
        await corrections.save(trimmed, for: row.original, pair: result.pair)
        corrected[row.id] = trimmed
    }

    func save() async {
        guard saveState == .ready, let data = result.image.pngData() else { return }
        saveState = .saving
        do {
            try await photos.save(data)
            saveState = .saved
        } catch {
            saveState = .ready
            saveError = AppError(error)
        }
    }
}
