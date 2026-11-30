import SwiftUI

@main
struct GameTranslatorMacApp: App {
    @State private var model = MacTranslatorModel()

    var body: some Scene {
        Window("مترجم الألعاب", id: "control") {
            ControlView(model: model)
        }
        .windowResizability(.contentSize)
    }
}
