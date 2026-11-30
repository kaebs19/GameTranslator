import Foundation
import Observation

/// "My corrections": the translations the user fixed by hand, to edit or remove.
@Observable
final class CorrectionsViewModel {
    private(set) var corrections: [Correction] = []
    private(set) var isLoaded = false
    private let store: CorrectionStore

    init(store: CorrectionStore) {
        self.store = store
    }

    var isEmpty: Bool { isLoaded && corrections.isEmpty }

    func load() async {
        corrections = await store.all()
        isLoaded = true
    }

    /// An empty text removes the correction.
    func update(_ correction: Correction, to translation: String) async {
        await store.save(translation, for: correction.original, pair: correction.pair)
        await load()
    }

    func remove(_ correction: Correction) async {
        await store.remove(correction.id)
        await load()
    }
}
