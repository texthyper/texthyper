import Foundation

/// `texthyper://articles/<id>`: opens an article in the app, from the share
/// extension's Saved card.
public enum ArticleLink {
    public static let scheme = "texthyper"

    public static func url(articleID: String) -> URL {
        URL(string: "\(scheme)://articles")!.appending(path: articleID)
    }

    public static func articleID(from url: URL) -> String? {
        guard url.scheme == scheme, url.host() == "articles", url.pathComponents.count == 2 else { return nil }
        return url.lastPathComponent
    }
}
