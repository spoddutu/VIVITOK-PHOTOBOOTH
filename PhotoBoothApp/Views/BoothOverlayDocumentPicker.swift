import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Presents `UIDocumentPicker` from a sheet host without SwiftUI `fileImporter` (which dismisses the parent sheet).
struct BoothOverlayDocumentPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let directoryURL: URL
    let onPick: (URL) -> Void

    func makeUIViewController(context: Context) -> BoothOverlayDocumentPickerHostViewController {
        let host = BoothOverlayDocumentPickerHostViewController()
        host.onReady = { host in
            context.coordinator.presentIfNeeded(from: host, directoryURL: directoryURL)
        }
        return host
    }

    func updateUIViewController(_ host: BoothOverlayDocumentPickerHostViewController, context: Context) {
        context.coordinator.isPresented = $isPresented
        context.coordinator.directoryURL = directoryURL
        context.coordinator.onPick = onPick
        host.onReady = { host in
            context.coordinator.presentIfNeeded(from: host, directoryURL: directoryURL)
        }
        if isPresented {
            context.coordinator.presentIfNeeded(from: host, directoryURL: directoryURL)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(isPresented: $isPresented, directoryURL: directoryURL, onPick: onPick)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        var isPresented: Binding<Bool>
        var directoryURL: URL
        var onPick: (URL) -> Void
        private weak var presentedPicker: UIDocumentPickerViewController?

        init(isPresented: Binding<Bool>, directoryURL: URL, onPick: @escaping (URL) -> Void) {
            self.isPresented = isPresented
            self.directoryURL = directoryURL
            self.onPick = onPick
        }

        func presentIfNeeded(from host: UIViewController, directoryURL: URL) {
            guard isPresented.wrappedValue else { return }
            if presentedPicker != nil || host.presentedViewController != nil { return }

            try? FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

            let types: [UTType] = [.png, .image]
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
            picker.delegate = self
            picker.allowsMultipleSelection = false
            picker.directoryURL = directoryURL
            presentedPicker = picker
            host.present(picker, animated: true)
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            presentedPicker = nil
            isPresented.wrappedValue = false
            guard let url = urls.first else { return }
            onPick(url)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            presentedPicker = nil
            isPresented.wrappedValue = false
        }
    }
}

final class BoothOverlayDocumentPickerHostViewController: UIViewController {
    var onReady: ((UIViewController) -> Void)?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        onReady?(self)
    }
}