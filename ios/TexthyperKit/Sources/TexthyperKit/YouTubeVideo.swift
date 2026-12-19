import Foundation

/// A saved YouTube link. Its article is the video's description; the reader
/// shows the video above it and opens it in YouTube.
///
/// Reads the same video IDs from the same addresses as the server
/// (`Article::YoutubeVideo.id_for` in app/models/article/youtube_video.rb)
/// and the Android app (`YouTubeVideo.kt`). Change all three together.
public struct YouTubeVideo: Equatable, Sendable {
    public let id: String

    static let hosts: Set<String> = [
        "youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com",
        "youtube-nocookie.com", "www.youtube-nocookie.com",
    ]
    static let shortHost = "youtu.be"
    static let pathPrefixes: Set<String> = ["shorts", "live", "embed", "v"]

    /// The video an article's address points at, or nil for anything else
    /// (a channel page, a playlist, another site).
    public init?(url: String) {
        guard let components = URLComponents(string: url),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = components.host?.lowercased()
        else { return nil }

        let segments = components.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false).dropFirst().map(String.init)
        let id: String? = if host == Self.shortHost {
            segments.first
        } else if Self.hosts.contains(host) {
            if components.percentEncodedPath == "/watch" {
                // The last `v`, as Ruby's `decode_www_form(...).to_h` takes it.
                components.queryItems?.last { $0.name == "v" }?.value
            } else if segments.count >= 2, Self.pathPrefixes.contains(segments[0]) {
                segments[1]
            } else {
                nil
            }
        } else {
            nil
        }
        guard let id, Self.isVideoID(id) else { return nil }
        self.id = id
    }

    public var watchURL: URL {
        URL(string: "https://www.youtube.com/watch?v=\(id)")!
    }

    /// The article's lead image when it has one, else YouTube's own.
    public func thumbnailURL(leadImage: String?) -> URL {
        if let leadImage, let url = URL(string: leadImage), url.scheme != nil {
            return url
        }
        return youTubeThumbnailURL
    }

    /// The thumbnail every video has, also the fallback when the lead image
    /// doesn't load.
    public var youTubeThumbnailURL: URL {
        URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg")!
    }

    /// Eleven letters, digits, `-` or `_`.
    static func isVideoID(_ id: String) -> Bool {
        id.utf8.count == 11 && id.unicodeScalars.allSatisfy { scalar in
            scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar) || scalar == "-" || scalar == "_")
        }
    }
}
