import Foundation

enum WebResourceLocator {
    static func webRootURL(fileManager: FileManager = .default) -> URL? {
        let candidates = [
            Bundle.main.resourceURL?.appendingPathComponent("Web", isDirectory: true),
            Bundle.module.resourceURL?.appendingPathComponent("Web", isDirectory: true)
        ].compactMap { $0 }

        return candidates.first { candidate in
            var isDirectory: ObjCBool = false
            return fileManager.fileExists(atPath: candidate.path, isDirectory: &isDirectory)
                && isDirectory.boolValue
        }
    }
}
