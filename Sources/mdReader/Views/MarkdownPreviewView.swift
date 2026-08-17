import AppKit
import SwiftUI
@preconcurrency import WebKit

struct MarkdownPreviewView: NSViewRepresentable {
    let markdown: String
    let documentURL: URL?
    let searchRequest: SearchRequest

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        context.coordinator.makeWebView(documentURL: documentURL)
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.update(
            webView: webView,
            markdown: markdown,
            documentURL: documentURL,
            searchRequest: searchRequest
        )
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        coordinator.invalidate()
        webView.navigationDelegate = nil
        webView.stopLoading()
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        private let resourceHandler = LocalResourceSchemeHandler()
        private weak var webView: WKWebView?
        private var renderWorkItem: DispatchWorkItem?
        private var renderTask: Task<Void, Never>?
        private var latestMarkdown = ""
        private var latestSearchRequest = SearchRequest()
        private var lastDocumentURL: URL?
        private var lastSearchSequence: Int?
        private var revision = 0
        private var isPageReady = false
        private var isInvalidated = false

        func makeWebView(documentURL: URL?) -> WKWebView {
            resourceHandler.updateDocumentURL(documentURL)
            lastDocumentURL = documentURL?.standardizedFileURL

            let configuration = WKWebViewConfiguration()
            configuration.websiteDataStore = .nonPersistent()
            configuration.setURLSchemeHandler(
                resourceHandler,
                forURLScheme: LocalResourceSchemeHandler.scheme
            )
            configuration.defaultWebpagePreferences.allowsContentJavaScript = true

            let webView = WKWebView(frame: .zero, configuration: configuration)
            webView.navigationDelegate = self
            webView.allowsMagnification = true
            webView.allowsLinkPreview = true
            self.webView = webView

            loadPreviewPage(in: webView)
            return webView
        }

        func update(
            webView: WKWebView,
            markdown: String,
            documentURL: URL?,
            searchRequest: SearchRequest
        ) {
            guard !isInvalidated else { return }

            let normalizedDocumentURL = documentURL?.standardizedFileURL
            let documentChanged = normalizedDocumentURL != lastDocumentURL
            let markdownChanged = markdown != latestMarkdown || revision == 0

            latestMarkdown = markdown
            latestSearchRequest = searchRequest

            if documentChanged {
                lastDocumentURL = normalizedDocumentURL
                resourceHandler.updateDocumentURL(documentURL)
                revision += 1
                isPageReady = false
                loadPreviewPage(in: webView)
            } else if markdownChanged {
                revision += 1
                scheduleRender(after: .milliseconds(175))
            }

            if lastSearchSequence != searchRequest.sequence {
                lastSearchSequence = searchRequest.sequence
                performSearch(searchRequest, in: webView)
            }
        }

        func invalidate() {
            isInvalidated = true
            renderWorkItem?.cancel()
            renderWorkItem = nil
            renderTask?.cancel()
            renderTask = nil
            webView = nil
        }

        private func loadPreviewPage(in webView: WKWebView) {
            let request = URLRequest(
                url: LocalResourceSchemeHandler.indexURL,
                cachePolicy: .reloadIgnoringLocalCacheData,
                timeoutInterval: 15
            )
            webView.load(request)
        }

        private func scheduleRender(after delay: DispatchTimeInterval) {
            renderWorkItem?.cancel()

            let workItem = DispatchWorkItem { [weak self] in
                self?.renderLatestMarkdown()
            }
            renderWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
        }

        private func renderLatestMarkdown() {
            guard !isInvalidated, isPageReady, let webView else { return }

            let markdown = latestMarkdown
            let renderRevision = revision
            renderTask = Task { [weak self, weak webView] in
                do {
                    _ = try await webView?.callAsyncJavaScript(
                        """
                        if (!window.mdReader || typeof window.mdReader.render !== "function") {
                            throw new Error("window.mdReader.render is unavailable");
                        }
                        return await window.mdReader.render(markdown, revision);
                        """,
                        arguments: [
                            "markdown": markdown,
                            "revision": renderRevision
                        ],
                        in: nil,
                        contentWorld: .page
                    )
                } catch {
                    guard !Task.isCancelled else { return }
                    NSLog("mdReader preview render failed: %@", error.localizedDescription)
                    return
                }

                guard let self,
                      let webView,
                      !Task.isCancelled,
                      !self.isInvalidated,
                      renderRevision == self.revision else {
                    return
                }
                self.performSearch(self.latestSearchRequest, in: webView)
            }
        }

        private func performSearch(_ request: SearchRequest, in webView: WKWebView) {
            let configuration = WKFindConfiguration()
            configuration.backwards = request.direction == .backward
            configuration.caseSensitive = false
            configuration.wraps = true
            webView.find(request.query, configuration: configuration) { _ in }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard webView.url?.scheme == LocalResourceSchemeHandler.scheme,
                  webView.url?.path == "/__mdreader__/index.html" else {
                return
            }

            isPageReady = true
            scheduleRender(after: .milliseconds(0))
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            guard !isInvalidated else { return }
            isPageReady = false
            loadPreviewPage(in: webView)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            preferences: WKWebpagePreferences,
            decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                preferences.allowsContentJavaScript = false
                decisionHandler(.cancel, preferences)
                return
            }

            if isPreviewPageURL(url) {
                preferences.allowsContentJavaScript = true
                decisionHandler(.allow, preferences)
                return
            }

            preferences.allowsContentJavaScript = false
            openLink(url)
            decisionHandler(.cancel, preferences)
        }

        private func isPreviewPageURL(_ url: URL) -> Bool {
            url.scheme?.lowercased() == LocalResourceSchemeHandler.scheme
                && url.host?.lowercased() == LocalResourceSchemeHandler.host
                && url.path == "/__mdreader__/index.html"
        }

        private func openLink(_ url: URL) {
            let scheme = url.scheme?.lowercased()

            if scheme == LocalResourceSchemeHandler.scheme,
               let localURL = resourceHandler.localDocumentFileURL(for: url) {
                openLocalFile(localURL)
                return
            }

            if url.isFileURL {
                openLocalFile(url)
                return
            }

            if scheme == "http" || scheme == "https" || scheme == "mailto" {
                NSWorkspace.shared.open(url)
            }
        }

        private func openLocalFile(_ url: URL) {
            if ["md", "markdown", "mdown", "mkd", "mkdn"].contains(url.pathExtension.lowercased()) {
                DocumentOpeningService.open(url)
            } else {
                NSWorkspace.shared.open(url)
            }
        }
    }
}
