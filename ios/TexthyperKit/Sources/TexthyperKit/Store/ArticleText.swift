import Foundation

/// An article's body as plain paragraphs, from its offline HTML: what is
/// read aloud, summarized and translated. Headings, list items and quotes
/// are paragraphs of their own; code, figures' images and scripts are left
/// out.
public struct ArticleText: Sendable, Equatable {
    public let paragraphs: [String]

    public init(paragraphs: [String]) {
        self.paragraphs = paragraphs
    }

    public init(html: String) {
        var text = html
        for pattern in [#"(?s)<!--.*?-->"#, #"(?s)<(script|style|pre|svg|noscript|template)\b[^>]*>.*?</\1\s*>"#] {
            text = text.replacingOccurrences(of: pattern, with: " ", options: [.regularExpression, .caseInsensitive])
        }
        // Line breaks in the source are spaces; only block tags end a paragraph.
        text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        let blocks = #"</?(p|div|section|article|h[1-6]|li|ul|ol|blockquote|figcaption|figure|tr|td|th|table|header|footer|aside|dd|dt)\b[^>]*>|<br\s*/?>|<hr\b[^>]*>"#
        text = text.replacingOccurrences(of: blocks, with: "\n", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        paragraphs = text.components(separatedBy: "\n")
            .map { Self.decodeEntities($0).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    public var string: String {
        paragraphs.joined(separator: "\n\n")
    }

    public var wordCount: Int {
        paragraphs.reduce(0) { $0 + $1.split(whereSeparator: \.isWhitespace).count }
    }

    /// The opening paragraphs, up to about that many words: what fits a
    /// small model's context when the whole article doesn't.
    public func prefix(words limit: Int) -> ArticleText {
        var kept: [String] = []
        var count = 0
        for paragraph in paragraphs {
            let words = paragraph.split(whereSeparator: \.isWhitespace)
            if count + words.count > limit {
                let room = limit - count
                if room > 20 {
                    kept.append(words.prefix(room).joined(separator: " ") + "…")
                }
                break
            }
            kept.append(paragraph)
            count += words.count
        }
        return ArticleText(paragraphs: kept)
    }

    private static let entities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
        "mdash": "—", "ndash": "–", "hellip": "…", "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”",
        "shy": "", "zwj": "", "zwnj": "", "thinsp": " ", "ensp": " ", "emsp": " ", "middot": "·", "copy": "©",
    ]

    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = ""
        var rest = Substring(text)
        while let amp = rest.firstIndex(of: "&") {
            result += rest[..<amp]
            let after = rest[rest.index(after: amp)...]
            guard let semi = after.prefix(10).firstIndex(of: ";") else {
                result += "&"
                rest = after
                continue
            }
            let name = after[..<semi]
            if let decoded = decode(entity: name) {
                result += decoded
                rest = after[after.index(after: semi)...]
            } else {
                result += "&"
                rest = after
            }
        }
        return result + rest
    }

    private static func decode(entity name: Substring) -> String? {
        if name.hasPrefix("#x") || name.hasPrefix("#X") {
            return UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String($0) }
        }
        if name.hasPrefix("#") {
            return UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map { String($0) }
        }
        return entities[String(name)]
    }
}

public extension ArticleStorage {
    /// The offline copy as plain text, or nil before it is downloaded.
    func text(articleID: String) -> ArticleText? {
        content(articleID: articleID).map(ArticleText.init(html:))
    }
}

/// Key points made on the device for one version of an article's text, kept
/// beside its offline copy so they are made once.
public struct KeyPoints: Codable, Sendable, Equatable {
    public let contentVersion: String
    public let points: [String]
    /// Made from the opening of an article too long for the model.
    public let partial: Bool

    public init(contentVersion: String, points: [String], partial: Bool) {
        self.contentVersion = contentVersion
        self.points = points
        self.partial = partial
    }
}

public extension ArticleStorage {
    func keyPoints(articleID: String, contentVersion: String) -> KeyPoints? {
        guard let data = try? Data(contentsOf: directory(for: articleID).appending(path: "keypoints.json")),
              let points = try? JSONDecoder().decode(KeyPoints.self, from: data),
              points.contentVersion == contentVersion
        else { return nil }
        return points
    }

    func writeKeyPoints(_ points: KeyPoints, articleID: String) throws {
        let dir = directory(for: articleID)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try JSONEncoder().encode(points).write(to: dir.appending(path: "keypoints.json"), options: .atomic)
    }
}
