import CryptoKit
import Foundation

/// Offline copies of article bodies and their images, one directory per
/// article in the app group container:
///
///     Articles/<id>/content.html
///     Articles/<id>/images.json      remote URL → file name
///     Articles/<id>/images/<sha>.<ext>
public struct ArticleStorage: Sendable {
    public let root: URL

    public init(root: URL = AppGroup.containerURL.appending(path: "Articles")) {
        self.root = root
    }

    public static func temporary() -> ArticleStorage {
        ArticleStorage(root: FileManager.default.temporaryDirectory.appending(path: "TexthyperArticles-\(UUID().uuidString)"))
    }

    public func directory(for articleID: String) -> URL {
        root.appending(path: articleID)
    }

    // MARK: Content

    public func writeContent(_ html: String, articleID: String) throws {
        let dir = directory(for: articleID)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(html.utf8).write(to: dir.appending(path: "content.html"), options: .atomic)
    }

    public func content(articleID: String) -> String? {
        guard let data = try? Data(contentsOf: directory(for: articleID).appending(path: "content.html")) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    public func hasContent(articleID: String) -> Bool {
        FileManager.default.fileExists(atPath: directory(for: articleID).appending(path: "content.html").path())
    }

    // MARK: Images

    public func imageManifest(articleID: String) -> [String: String] {
        guard let data = try? Data(contentsOf: directory(for: articleID).appending(path: "images.json")),
              let manifest = try? JSONDecoder().decode([String: String].self, from: data)
        else {
            return [:]
        }
        return manifest
    }

    public func writeImage(_ data: Data, remoteURL: URL, articleID: String) throws {
        let dir = directory(for: articleID).appending(path: "images")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = Self.fileName(for: remoteURL)
        try data.write(to: dir.appending(path: name), options: .atomic)
        var manifest = imageManifest(articleID: articleID)
        manifest[remoteURL.absoluteString] = name
        let manifestData = try JSONEncoder().encode(manifest)
        try manifestData.write(to: directory(for: articleID).appending(path: "images.json"), options: .atomic)
    }

    public func imageURL(articleID: String, fileName: String) -> URL {
        directory(for: articleID).appending(path: "images").appending(path: fileName)
    }

    public func imageData(articleID: String, fileName: String) -> Data? {
        // Only serve files from inside the article's images folder.
        guard !fileName.contains("/"), !fileName.contains("..") else { return nil }
        return try? Data(contentsOf: imageURL(articleID: articleID, fileName: fileName))
    }

    static func fileName(for url: URL) -> String {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        let hex = digest.prefix(12).map { String(format: "%02x", $0) }.joined()
        let ext = url.pathExtension.lowercased()
        let allowed: Set<String> = ["jpg", "jpeg", "png", "gif", "webp", "avif", "svg", "heic"]
        return allowed.contains(ext) ? "\(hex).\(ext)" : hex
    }

    /// Absolute `http(s)` image sources in the HTML, in document order, deduplicated.
    public static func imageURLs(in html: String) -> [URL] {
        let pattern = #"<img\b[^>]*?\bsrc\s*=\s*["']([^"']+)["']"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let range = NSRange(html.startIndex..., in: html)
        var seen = Set<String>()
        var urls: [URL] = []
        for match in regex.matches(in: html, options: [], range: range) {
            guard let r = Range(match.range(at: 1), in: html) else { continue }
            let source = String(html[r])
            guard let url = URL(string: source), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { continue }
            if seen.insert(url.absoluteString).inserted {
                urls.append(url)
            }
        }
        return urls
    }

    // MARK: Lifecycle

    public func delete(articleID: String) {
        try? FileManager.default.removeItem(at: directory(for: articleID))
    }

    public func deleteAll() {
        try? FileManager.default.removeItem(at: root)
    }

    public func totalSize() -> Int64 {
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }
}
