import AppKit
import SwiftUI

/// A clear, click-through panel over the subtitle region of the game window, above full-screen apps too.
/// It is not part of what is captured: only the game window itself is streamed.
@MainActor
final class OverlayController {
    private unowned let model: MacTranslatorModel
    private lazy var panel: NSPanel = makePanel()

    init(model: MacTranslatorModel) { self.model = model }

    func show() {
        refresh()
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func hide() { panel.orderOut(nil) }

    /// Moves the panel to the region of the window as it is now.
    func refresh() {
        guard let window = model.windowFrame, let screenHeight = NSScreen.screens.first?.frame.height else { return }
        let region = OverlayGeometry.region(model.region, in: window)
        panel.setFrame(OverlayGeometry.appKitRect(fromWindowList: region, mainScreenHeight: screenHeight), display: true)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.sharingType = .none
        panel.contentView = NSHostingView(rootView: OverlayView(model: model))
        return panel
    }
}

/// The Arabic, drawn where the English is (or at the bottom of the region when its place is unknown).
struct OverlayView: View {
    let model: MacTranslatorModel

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                if model.showsRegion {
                    Rectangle()
                        .strokeBorder(Color.orange, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                }
                if let subtitle = model.subtitle {
                    let box = subtitle.box.map { OverlayGeometry.box($0, relativeTo: model.region) }
                    Text(verbatim: subtitle.arabic.joined(separator: "\n"))
                        .font(.system(size: model.fontSize, weight: .semibold))
                        .foregroundStyle(.white)
                        .shadow(color: .black, radius: 2)
                        .multilineTextAlignment(.center)
                        .environment(\.layoutDirection, .rightToLeft)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(model.coversEnglish ? Color.black.opacity(0.88) : .clear, in: .rect(cornerRadius: 8))
                        .frame(maxWidth: proxy.size.width)
                        .position(
                            x: proxy.size.width / 2,
                            y: min(max((box?.midY ?? 0.75) * proxy.size.height, 0), proxy.size.height)
                        )
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}
