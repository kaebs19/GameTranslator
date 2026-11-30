import SwiftUI

/// The user's glossary: each corrected line, editable, removable with a swipe.
struct CorrectionsScreen: View {
    @State private var viewModel: CorrectionsViewModel
    @State private var editing: Correction?

    init(viewModel: CorrectionsViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        content
            .navigationTitle(Text(.correctionsTitle))
            .navigationBarTitleDisplayMode(.inline)
            .appScreenBackground()
            .task { await viewModel.load() }
            .correctionEditor(item: $editing) { correction, text in
                Task { await viewModel.update(correction, to: text) }
            }
    }

    @ViewBuilder private var content: some View {
        if viewModel.isEmpty {
            ContentUnavailableView {
                AppLabel(.correctionsEmpty, icon: "character.book.closed")
            } description: {
                Text(.correctionsEmptyHint)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                Section {
                    ForEach(viewModel.corrections) { correction in
                        Button { editing = correction } label: {
                            TranslatedTextRow(original: correction.original, translation: correction.translation)
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button(role: .destructive) {
                                Task { await viewModel.remove(correction) }
                            } label: {
                                AppLabel(.commonDelete, icon: "trash")
                            }
                        }
                    }
                } footer: {
                    Text(.correctionsFooter)
                }
                .listRowBackground(Color.appSurface)
            }
        }
    }
}

/// Alert with one text field, prefilled with the current translation.
private struct CorrectionEditor<Item: Identifiable>: ViewModifier {
    @Binding var item: Item?
    let current: (Item) -> String
    let save: (Item, String) -> Void
    @State private var text = ""

    func body(content: Content) -> some View {
        content
            .alert(Text(.correctionsEdit), isPresented: isPresented, presenting: item) { item in
                TextField(text: $text) { Text(.correctionsPlaceholder) }
                Button(String(localized: .commonCancel), role: .cancel) {}
                Button(String(localized: .commonSave)) { save(item, text) }
            } message: { _ in
                Text(.correctionsEditHint)
            }
            .onChange(of: item?.id) { _, _ in
                if let item { text = current(item) }
            }
    }

    private var isPresented: Binding<Bool> {
        Binding { item != nil } set: { if !$0 { item = nil } }
    }
}

extension View {
    func correctionEditor(item: Binding<Correction?>, save: @escaping (Correction, String) -> Void) -> some View {
        modifier(CorrectionEditor(item: item, current: \.translation, save: save))
    }

    func correctionEditor<Item: Identifiable>(
        item: Binding<Item?>, current: @escaping (Item) -> String, save: @escaping (Item, String) -> Void
    ) -> some View {
        modifier(CorrectionEditor(item: item, current: current, save: save))
    }
}
