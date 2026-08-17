import Foundation
import UniformTypeIdentifiers
import WebKit

final class LocalResourceSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "mdreader-resource"
    static let host = "document"
    static let indexURL = URL(string: "mdreader-resource://document/__mdreader__/index.html")!

    private static let webPathPrefix = "/__mdreader__/"

    private let lock = NSLock()
    private let webRootURL: URL?
    private var documentDirectoryURL: URL?

    init(webRootURL: URL? = WebResourceLocator.webRootURL()) {
        self.webRootURL = webRootURL
        super.init()
    }

    func updateDocumentURL(_ documentURL: URL?) {
        let directoryURL: URL?
        if let documentURL, documentURL.isFileURL {
            directoryURL = documentURL.deletingLastPathComponent()
        } else {
            directoryURL = nil
        }

        lock.lock()
        documentDirectoryURL = directoryURL
        lock.unlock()
    }

    func localDocumentFileURL(for resourceURL: URL) -> URL? {
        guard let relativePath = relativePath(
            for: resourceURL,
            allowingWebResources: false
        ) else {
            return nil
        }

        return secureFileURL(
            rootURL: currentDocumentDirectoryURL(),
            relativePath: relativePath
        )
    }

    func webView(
        _ webView: WKWebView,
        start urlSchemeTask: any WKURLSchemeTask
    ) {
        let request = urlSchemeTask.request
        let method = (request.httpMethod ?? "GET").uppercased()

        guard method == "GET" || method == "HEAD" else {
            urlSchemeTask.didFailWithError(error(
                code: .unsupportedURL,
                url: request.url,
                description: "Only GET and HEAD are supported."
            ))
            return
        }

        guard let requestURL = request.url,
              let resolvedResource = resolvedResource(for: requestURL) else {
            urlSchemeTask.didFailWithError(error(
                code: .fileDoesNotExist,
                url: request.url,
                description: "The requested local resource is unavailable."
            ))
            return
        }

        do {
            let values = try resolvedResource.fileURL.resourceValues(forKeys: [
                .contentTypeKey,
                .fileSizeKey,
                .isReadableKey,
                .isRegularFileKey
            ])

            guard values.isRegularFile == true, values.isReadable != false else {
                throw error(
                    code: .noPermissionsToReadFile,
                    url: requestURL,
                    description: "The requested resource is not a readable regular file."
                )
            }

            let mimeType = Self.mimeType(
                for: resolvedResource.fileURL,
                contentType: values.contentType
            )
            let textEncodingName = Self.isTextual(mimeType: mimeType) ? "utf-8" : nil
            let expectedLength = values.fileSize ?? -1
            let response = URLResponse(
                url: requestURL,
                mimeType: mimeType,
                expectedContentLength: expectedLength,
                textEncodingName: textEncodingName
            )

            urlSchemeTask.didReceive(response)
            if method == "GET" {
                let data = try Data(contentsOf: resolvedResource.fileURL, options: .mappedIfSafe)
                urlSchemeTask.didReceive(data)
            }
            urlSchemeTask.didFinish()
        } catch {
            urlSchemeTask.didFailWithError(error)
        }
    }

    func webView(
        _ webView: WKWebView,
        stop urlSchemeTask: any WKURLSchemeTask
    ) {
        // Reads are completed synchronously in start(_:), so there is no pending work to cancel.
    }

    private struct ResolvedResource {
        let fileURL: URL
    }

    private func resolvedResource(for requestURL: URL) -> ResolvedResource? {
        guard let path = decodedPath(for: requestURL) else { return nil }

        if path.hasPrefix(Self.webPathPrefix) {
            let relativePath = String(path.dropFirst(Self.webPathPrefix.count))
            guard let fileURL = secureFileURL(
                rootURL: webRootURL,
                relativePath: relativePath
            ) else {
                return nil
            }
            return ResolvedResource(fileURL: fileURL)
        }

        guard let relativePath = relativePath(
            fromDecodedPath: path,
            allowingWebResources: false
        ), let fileURL = secureFileURL(
            rootURL: currentDocumentDirectoryURL(),
            relativePath: relativePath
        ) else {
            return nil
        }

        return ResolvedResource(fileURL: fileURL)
    }

    private func relativePath(
        for resourceURL: URL,
        allowingWebResources: Bool
    ) -> String? {
        guard let path = decodedPath(for: resourceURL) else { return nil }
        return relativePath(
            fromDecodedPath: path,
            allowingWebResources: allowingWebResources
        )
    }

    private func relativePath(
        fromDecodedPath path: String,
        allowingWebResources: Bool
    ) -> String? {
        guard path.hasPrefix("/"), !path.hasPrefix("//") else { return nil }
        if !allowingWebResources, path.hasPrefix(Self.webPathPrefix) {
            return nil
        }

        let relativePath = String(path.dropFirst())
        let components = relativePath.split(
            separator: "/",
            omittingEmptySubsequences: false
        )
        guard !relativePath.isEmpty,
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            return nil
        }

        return relativePath
    }

    private func decodedPath(for url: URL) -> String? {
        guard url.scheme?.lowercased() == Self.scheme,
              url.host?.lowercased() == Self.host,
              url.user == nil,
              url.password == nil,
              url.port == nil,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let decodedPath = components.percentEncodedPath.removingPercentEncoding else {
            return nil
        }

        return decodedPath
    }

    private func currentDocumentDirectoryURL() -> URL? {
        lock.lock()
        defer { lock.unlock() }
        return documentDirectoryURL
    }

    private func secureFileURL(rootURL: URL?, relativePath: String) -> URL? {
        guard let rootURL, rootURL.isFileURL else { return nil }

        let resolvedRoot = rootURL
            .standardizedFileURL
            .resolvingSymlinksInPath()
        let candidate = rootURL
            .appendingPathComponent(relativePath, isDirectory: false)
            .standardizedFileURL
            .resolvingSymlinksInPath()

        let rootComponents = resolvedRoot.pathComponents
        let candidateComponents = candidate.pathComponents
        guard candidateComponents.count > rootComponents.count,
              candidateComponents.starts(with: rootComponents) else {
            return nil
        }

        do {
            let values = try candidate.resourceValues(forKeys: [
                .isReadableKey,
                .isRegularFileKey
            ])
            guard values.isRegularFile == true, values.isReadable != false else {
                return nil
            }
            return candidate
        } catch {
            return nil
        }
    }

    private func error(
        code: URLError.Code,
        url: URL?,
        description: String
    ) -> NSError {
        var userInfo: [String: Any] = [NSLocalizedDescriptionKey: description]
        if let url {
            userInfo[NSURLErrorKey] = url
        }
        return NSError(domain: NSURLErrorDomain, code: code.rawValue, userInfo: userInfo)
    }

    private static func mimeType(for url: URL, contentType: UTType?) -> String {
        if let mimeType = contentType?.preferredMIMEType {
            return mimeType
        }

        switch url.pathExtension.lowercased() {
        case "css": return "text/css"
        case "html", "htm": return "text/html"
        case "js", "mjs": return "text/javascript"
        case "json", "map": return "application/json"
        case "svg": return "image/svg+xml"
        case "wasm": return "application/wasm"
        case "woff": return "font/woff"
        case "woff2": return "font/woff2"
        default: return "application/octet-stream"
        }
    }

    private static func isTextual(mimeType: String) -> Bool {
        mimeType.hasPrefix("text/")
            || mimeType == "application/json"
            || mimeType == "image/svg+xml"
            || mimeType == "application/javascript"
    }
}
