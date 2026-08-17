import AppKit
import Foundation

@MainActor
enum DocumentOpeningService {
    static func open(_ url: URL) {
        guard url.isFileURL else {
            NSWorkspace.shared.open(url)
            return
        }

        NSDocumentController.shared.openDocument(
            withContentsOf: url,
            display: true
        ) { _, _, error in
            if let error {
                NSAlert(error: error).runModal()
            }
        }
    }
}
