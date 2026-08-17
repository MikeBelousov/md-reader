import AppKit
import Foundation

@MainActor
final class RecentDocumentsStore: ObservableObject {
    static let shared = RecentDocumentsStore()

    @Published private(set) var documents: [URL] = []

    private let defaultsKey = "recentMarkdownDocumentPaths"
    private let maximumCount = 12

    private init() {
        let storedPaths = UserDefaults.standard.stringArray(forKey: defaultsKey) ?? []
        documents = Array(
            storedPaths
                .map { URL(fileURLWithPath: $0) }
                .filter(\.isExistingMarkdownFile)
                .prefix(maximumCount)
        )
    }

    func register(_ url: URL?) {
        guard let url else { return }
        let canonicalURL = url.standardizedFileURL
        var urls = combinedRecentURLs().filter { $0.standardizedFileURL != canonicalURL }
        urls.insert(canonicalURL, at: 0)
        persist(Array(urls.prefix(maximumCount)))
        NSDocumentController.shared.noteNewRecentDocumentURL(canonicalURL)
        refresh()
    }

    func refresh() {
        documents = Array(combinedRecentURLs().filter(\.isExistingMarkdownFile).prefix(maximumCount))
    }

    private func combinedRecentURLs() -> [URL] {
        let storedPaths = UserDefaults.standard.stringArray(forKey: defaultsKey) ?? []
        let storedURLs = storedPaths.map { URL(fileURLWithPath: $0) }
        let systemURLs = NSDocumentController.shared.recentDocumentURLs

        var seen = Set<String>()
        return (storedURLs + systemURLs).filter { url in
            let path = url.standardizedFileURL.path
            return seen.insert(path).inserted
        }
    }

    private func persist(_ urls: [URL]) {
        UserDefaults.standard.set(urls.map(\.path), forKey: defaultsKey)
    }
}

private extension URL {
    var isExistingMarkdownFile: Bool {
        guard isFileURL, FileManager.default.fileExists(atPath: path) else { return false }
        return ["md", "markdown", "mdown", "mkd", "mkdn"].contains(pathExtension.lowercased())
    }
}
