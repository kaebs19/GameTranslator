import SwiftUI
import UIKit

/// The system camera for one photo of a screen. The photo is handed over as JPEG and is never saved
/// to the photo library.
struct SnapshotCamera: UIViewControllerRepresentable {
    let take: (Data) -> Void
    let cancel: () -> Void

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(take: take, cancel: cancel) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let take: (Data) -> Void
        let cancel: () -> Void

        init(take: @escaping (Data) -> Void, cancel: @escaping () -> Void) {
            self.take = take
            self.cancel = cancel
        }

        func imagePickerController(
            _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            // JPEG keeps the orientation, which ImageLoader applies.
            guard let data = (info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.9) else { return cancel() }
            take(data)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { cancel() }
    }
}
