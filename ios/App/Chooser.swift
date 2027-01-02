import UIKit
import UniformTypeIdentifiers

/// The system window that picks an archive or a folder.
///
/// It is opened by hand: the ready one of SwiftUI took its kind of file from a value that was set in the same moment, and on
/// two players' phones (iOS 27.0, reports of 2027-01-02) "Choose archive" then offered no archive, "Choose folder" no
/// folder, and "Open" did nothing. Here every press makes its own window with its own kind.
@MainActor
final class Chooser: NSObject, UIDocumentPickerDelegate {
    private static var open: Chooser?
    private let done: (URL) -> Void

    private init(done: @escaping (URL) -> Void) { self.done = done }

    static func show(_ type: UTType, done: @escaping (URL) -> Void) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard var top = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        let chooser = Chooser(done: done)
        let window = UIDocumentPickerViewController(forOpeningContentTypes: [type], asCopy: false)
        window.delegate = chooser
        window.allowsMultipleSelection = false
        open = chooser
        top.present(window, animated: true)
    }

    nonisolated func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        Task { @MainActor in
            if let url = urls.first { done(url) }
            Self.open = nil
        }
    }

    nonisolated func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        Task { @MainActor in Self.open = nil }
    }
}
