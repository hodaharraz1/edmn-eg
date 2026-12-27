import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// A file the user chose: the name to send it under and the bytes, which live in memory only until they are sent.
struct PickedFile {
    let name: String
    let bytes: Data
}

/// The photo pipeline every upload uses, matching the Flutter one: decode, bound to 1600px on the longest side and
/// re-encode as JPEG q80. The re-encode is what drops the EXIF block, the shooting location above all. Nil when the data
/// is not an image.
enum AzmnPhotos {
    static let maxSide: CGFloat = 1600
    static let quality: CGFloat = 0.8

    static func prepare(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let longest = max(image.size.width, image.size.height)
        let target: CGSize
        if longest <= maxSide {
            target = image.size
        } else {
            let ratio = maxSide / longest
            target = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
        }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: quality)
    }
}

/// Picking and saving, from any screen: camera capture, gallery pick, a document, and saving an attachment.
///
/// The whole app shares one instance, because the system pickers are presented over the key window and two of them at
/// once is a crash waiting to happen.
@MainActor
final class FilePicking: NSObject, ObservableObject {
    static let shared = FilePicking()

    private var onPhoto: ((PickedFile) -> Void)?
    private var onDocument: ((PickedFile) -> Void)?

    /// Camera capture. Requires NSCameraUsageDescription in the app's Info.plist; on a device without a camera it does
    /// nothing rather than crashing.
    func capture(_ onPicked: @escaping (PickedFile) -> Void) {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else { return }
        onPhoto = onPicked
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = self
        present(picker)
    }

    /// Gallery pick. The photo picker needs no photo-library permission, so there is no prompt.
    func gallery(_ onPicked: @escaping (PickedFile) -> Void) {
        onPhoto = onPicked
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        present(picker)
    }

    /// The formats the server sniffs and accepts (jpeg, png, webp, and pdf when allowed). HEIC is absent on purpose: the
    /// server rejects it, so offering it would let a user pick a file that can never upload.
    func pickFile(allowPdf: Bool, _ onPicked: @escaping (PickedFile) -> Void) {
        onDocument = onPicked
        var types: [UTType] = [.jpeg, .png, .webP]
        if allowPdf { types.append(.pdf) }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        present(picker)
    }

    /// Saving a private attachment is an explicit user action; nothing is written to disk while merely viewing chat.
    func save(name: String, bytes: Data) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try bytes.write(to: url, options: .atomic)
        } catch {
            return
        }
        let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
        picker.delegate = self
        present(picker)
    }

    /// Flutter's `share_plus` file share (`share.dart:24-25`): the bytes go to one file in the temporary directory and
    /// the system sheet offers it to every app the user has. The order receipt is the file shared this way today.
    func share(name: String, bytes: Data) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try bytes.write(to: url, options: .atomic)
        } catch {
            return
        }
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        // A popover on iPad needs an anchor or presenting it is a crash.
        if let popover = controller.popoverPresentationController, let view = Self.keyWindow?.rootViewController?.view {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        present(controller)
    }

    private func present(_ controller: UIViewController) {
        guard let root = Self.keyWindow?.rootViewController else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        top.present(controller, animated: true)
    }

    private static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
    }
}

extension FilePicking: PHPickerViewControllerDelegate {
    nonisolated func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider, provider.canLoadObject(ofClass: UIImage.self) else { return }
        provider.loadObject(ofClass: UIImage.self) { object, _ in
            guard let image = object as? UIImage, let data = image.jpegData(compressionQuality: 1) else { return }
            Task { @MainActor in
                guard let prepared = AzmnPhotos.prepare(data) else { return }
                let callback = self.onPhoto
                self.onPhoto = nil
                callback?(PickedFile(name: "gallery.jpg", bytes: prepared))
            }
        }
    }
}

extension FilePicking: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    nonisolated func imagePickerController(
        _ picker: UIImagePickerController,
        didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
        picker.dismiss(animated: true)
        let image = info[.originalImage] as? UIImage
        Task { @MainActor in
            let callback = self.onPhoto
            self.onPhoto = nil
            guard let image, let data = image.jpegData(compressionQuality: 1), let prepared = AzmnPhotos.prepare(data) else { return }
            callback?(PickedFile(name: "camera.jpg", bytes: prepared))
        }
    }

    nonisolated func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
        Task { @MainActor in self.onPhoto = nil }
    }
}

extension FilePicking: UIDocumentPickerDelegate {
    nonisolated func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let bytes = try? Data(contentsOf: url)
        Task { @MainActor in
            let callback = self.onDocument
            self.onDocument = nil
            guard let bytes else { return }
            callback?(PickedFile(name: url.lastPathComponent, bytes: bytes))
        }
    }

    nonisolated func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        Task { @MainActor in self.onDocument = nil }
    }
}

#if DEBUG
extension FilePicking {
    /// The system pickers run outside the app's process, and a simulator has no photos or files to pick. The purchase
    /// tour (LocalPurchaseTourUITests) launches a Debug build with `-azmnUITestFiles YES`, and every upload button then
    /// takes this small generated JPEG instead of opening a picker, so everything after the picker (the upload, the
    /// staff review, the order) runs for real. Nil in any other launch; a Release build has no such path at all.
    static var uiTestFile: PickedFile? {
        guard UserDefaults.standard.bool(forKey: "azmnUITestFiles") else { return nil }
        let size = CGSize(width: 400, height: 260)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        guard let data = image.jpegData(compressionQuality: 0.8) else { return nil }
        return PickedFile(name: "test.jpg", bytes: data)
    }
}
#endif
