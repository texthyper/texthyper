import Foundation

/// `texthyper://articles/<id>`: opens an article in the app, from the share
/// extension's Saved card. `?highlight=<id>` opens it at that highlight, from
/// the highlights widget.
public enum ArticleLink {
    public static let scheme = "texthyper"

    public static func url(articleID: String, highlightID: String? = nil) -> URL {
        let url = URL(string: "\(scheme)://articles")!.appending(path: articleID)
        guard let highlightID else { return url }
        return url.appending(queryItems: [URLQueryItem(name: "highlight", value: highlightID)])
    }

    public static func articleID(from url: URL) -> String? {
        guard url.scheme == scheme, url.host() == "articles", url.pathComponents.count == 2 else { return nil }
        return url.lastPathComponent
    }

    public static func highlightID(from url: URL) -> String? {
        guard articleID(from: url) != nil else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "highlight" }?.value
    }
}
