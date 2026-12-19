import Foundation
import Testing
@testable import TexthyperKit

/// The addresses `Article::YoutubeVideo.id_for` reads on the server.
struct YouTubeVideoTests {
    @Test(arguments: [
        "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
        "http://youtube.com/watch?v=dQw4w9WgXcQ&t=42s",
        "https://m.youtube.com/watch?feature=share&v=dQw4w9WgXcQ",
        "https://music.youtube.com/watch?v=dQw4w9WgXcQ",
        "https://WWW.YouTube.com/watch?v=dQw4w9WgXcQ",
        "https://youtu.be/dQw4w9WgXcQ",
        "https://youtu.be/dQw4w9WgXcQ?si=abc",
        "https://www.youtube.com/shorts/dQw4w9WgXcQ",
        "https://www.youtube.com/live/dQw4w9WgXcQ?feature=share",
        "https://www.youtube.com/embed/dQw4w9WgXcQ",
        "https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ",
        "https://youtube.com/v/dQw4w9WgXcQ",
        "https://www.youtube.com/shorts/dQw4w9WgXcQ/",
    ])
    func readsTheVideoID(url: String) {
        #expect(YouTubeVideo(url: url)?.id == "dQw4w9WgXcQ")
    }

    @Test func keepsDashesAndUnderscores() {
        #expect(YouTubeVideo(url: "https://youtu.be/a-b_c-d_e-f")?.id == "a-b_c-d_e-f")
    }

    @Test(arguments: [
        "https://www.youtube.com/@mkbhd",
        "https://www.youtube.com/channel/UCBJycsmduvYEL83R_U4JriQ",
        "https://www.youtube.com/playlist?list=PL123",
        "https://www.youtube.com/watch",
        "https://www.youtube.com/watch?v=short",
        "https://www.youtube.com/watch?v=dQw4w9WgXcQx",
        "https://www.youtube.com/shorts/dQw4w9WgXcQx",
        "https://www.youtube.com/shorts/",
        "https://www.youtube.com/",
        "https://youtu.be/",
        "https://example.com/watch?v=dQw4w9WgXcQ",
        "https://notyoutube.com/watch?v=dQw4w9WgXcQ",
        "ftp://youtube.com/watch?v=dQw4w9WgXcQ",
        "youtube.com/watch?v=dQw4w9WgXcQ",
        "https://www.youtube.com/watch?v=dQw4w9WgXc%21",
        "not a url",
        "",
    ])
    func ignoresAnythingElse(url: String) {
        #expect(YouTubeVideo(url: url) == nil)
    }

    @Test func opensTheWatchPage() {
        #expect(YouTubeVideo(url: "https://youtu.be/dQw4w9WgXcQ")?.watchURL.absoluteString == "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
    }

    @Test func thumbnailIsTheLeadImageElseYouTubes() throws {
        let video = try #require(YouTubeVideo(url: "https://youtu.be/dQw4w9WgXcQ"))
        #expect(video.thumbnailURL(leadImage: "https://i.ytimg.com/vi/dQw4w9WgXcQ/maxresdefault.jpg").absoluteString == "https://i.ytimg.com/vi/dQw4w9WgXcQ/maxresdefault.jpg")
        #expect(video.thumbnailURL(leadImage: nil).absoluteString == "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg")
        #expect(video.thumbnailURL(leadImage: "").absoluteString == "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg")
    }
}
