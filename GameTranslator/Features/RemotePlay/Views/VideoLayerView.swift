#if REMOTE_PLAY
import AVFoundation
import SwiftUI

/// Hosts the display layer, sized to the view.
struct VideoLayerView: UIViewRepresentable {
    let layer: AVSampleBufferDisplayLayer

    func makeUIView(context: Context) -> LayerHost {
        let view = LayerHost()
        view.backgroundColor = .black
        view.layer.addSublayer(layer)
        view.hosted = layer
        return view
    }

    func updateUIView(_ view: LayerHost, context: Context) {}

    final class LayerHost: UIView {
        var hosted: CALayer?

        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            hosted?.frame = bounds
            CATransaction.commit()
        }
    }
}

#endif
