import AppKit
import SwiftUI

@main
struct mdReaderApp: App {
    @StateObject private var recentDocuments = RecentDocumentsStore.shared

    init() {
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    var body: some Scene {
        DocumentGroup(newDocument: MarkdownDocument()) { configuration in
            DocumentRootView(
                document: configuration.$document,
                fileURL: configuration.fileURL,
                isEditable: configuration.isEditable
            )
            .environmentObject(recentDocuments)
        }
        .defaultSize(width: 1120, height: 720)
        .commands {
            SidebarCommands()
            MDReaderCommands()
        }
    }
}
