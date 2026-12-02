import SwiftUI
import UIKit

/// A picture shown full screen: pinch or double-tap to zoom, drag to look around.
/// Uses a UIScrollView, which zooms around the fingers and keeps the picture inside the screen.
struct ZoomableImageView: View {
    let image: UIImage
    let caption: LocalizedStringResource?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            ZoomingScrollView(image: image)
                .ignoresSafeArea()
            VStack {
                HStack {
                    AppButton(.commonClose, icon: "xmark") { dismiss() }
                        .buttonStyle(.icon)
                    Spacer()
                }
                Spacer()
                if let caption {
                    Text(caption)
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(AppSpacing.medium)
                        .background(.black.opacity(0.6), in: .rect(cornerRadius: AppRadius.small))
                }
            }
            .padding(AppSpacing.regular)
        }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
    }
}

private struct ZoomingScrollView: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> UIScrollView {
        let scroll = UIScrollView()
        scroll.delegate = context.coordinator
        scroll.minimumZoomScale = 1
        scroll.maximumZoomScale = 5
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.backgroundColor = .clear
        let view = UIImageView(image: image)
        view.contentMode = .scaleAspectFit
        view.isUserInteractionEnabled = true
        scroll.addSubview(view)
        context.coordinator.imageView = view
        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        scroll.addGestureRecognizer(doubleTap)
        return scroll
    }

    func updateUIView(_ scroll: UIScrollView, context: Context) {
        DispatchQueue.main.async {
            guard scroll.zoomScale == 1, let view = context.coordinator.imageView else { return }
            view.frame = scroll.bounds
            scroll.contentSize = scroll.bounds.size
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var imageView: UIImageView?

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

        @objc func doubleTapped(_ gesture: UITapGestureRecognizer) {
            guard let scroll = gesture.view as? UIScrollView else { return }
            if scroll.zoomScale > 1 {
                scroll.setZoomScale(1, animated: true)
            } else {
                let point = gesture.location(in: imageView)
                let size = CGSize(width: scroll.bounds.width / 2.5, height: scroll.bounds.height / 2.5)
                scroll.zoom(to: CGRect(origin: CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2), size: size), animated: true)
            }
        }
    }
}
