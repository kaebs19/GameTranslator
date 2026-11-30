import StoreKit
import SwiftUI

/// Shown over the home screen while an image is translated.
struct InstantTranslateScreen: View {
    let viewModel: InstantTranslateViewModel
    let makeResultViewModel: (TranslationResult) -> TranslationResultViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.appBackground.ignoresSafeArea())
                .navigationTitle(Text(.instantTitle))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
        }
        .task(id: viewModel.asksForReview) { await askForReviewIfDue() }
    }

    /// Waits a moment so the person sees the translated picture before iOS may ask for a rating.
    private func askForReviewIfDue() async {
        guard viewModel.asksForReview else { return }
        try? await Task.sleep(for: .seconds(2))
        guard !Task.isCancelled else { return }
        viewModel.asksForReview = false
        requestReview()
    }

    @ViewBuilder private var content: some View {
        switch viewModel.state {
        case .idle, .loading:
            LoadingView(title: .progressLoading)
        case .recognizing:
            LoadingView(title: .progressRecognizing)
        case .translating:
            LoadingView(title: .progressTranslating)
        case .finished(let result):
            TranslationResultView(viewModel: makeResultViewModel(result))
                .id(result.id)
        case .failed(let error):
            ErrorStateView(error: error, retry: retryAction, dismissTitle: .commonClose, dismiss: { dismiss() })
        }
    }

    private var retryAction: (() -> Void)? {
        guard viewModel.canRetry else { return nil }
        return { viewModel.retry() }
    }

    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            AppButton(.commonClose, icon: "xmark") { dismiss() }
        }
    }
}
