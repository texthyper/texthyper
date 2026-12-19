require "test_helper"

class Article::YoutubeVideoTest < ActiveSupport::TestCase
  OEMBED = %r{\Ahttps://www\.youtube\.com/oembed\?}
  WATCH = "https://www.youtube.com/watch?v=3DUXXTvx3iI"

  test "reads the video id from every kind of YouTube address" do
    {
      "https://www.youtube.com/watch?v=3DUXXTvx3iI" => "3DUXXTvx3iI",
      "https://youtube.com/watch?v=3DUXXTvx3iI&is=6jDXqTzxdfOQz-ZZ" => "3DUXXTvx3iI",
      "https://m.youtube.com/watch?feature=share&v=3DUXXTvx3iI" => "3DUXXTvx3iI",
      "https://music.youtube.com/watch?v=3DUXXTvx3iI" => "3DUXXTvx3iI",
      "https://youtu.be/r5O5MO3TY5I?si=9e29XJfXIwOjbij5" => "r5O5MO3TY5I",
      "https://youtube.com/shorts/ifmMutRbVJU?si=NE_naQSm4PsQ4_j1" => "ifmMutRbVJU",
      "https://youtube.com/live/aridAl98gXc?si=pGGPEyapizolEGVc" => "aridAl98gXc",
      "https://www.youtube.com/embed/-SjwWhTFVUg" => "-SjwWhTFVUg",
      "https://www.youtube-nocookie.com/embed/-SjwWhTFVUg" => "-SjwWhTFVUg"
    }.each do |url, id|
      assert_equal id, Article::YoutubeVideo.id_for(url), url
    end
  end

  test "a channel, a playlist or another site is not a video" do
    [
      "https://www.youtube.com/@tomsearch",
      "https://www.youtube.com/c/yogawithadriene",
      "https://www.youtube.com/playlist?list=PL123",
      "https://www.youtube.com/watch?v=short",
      "https://youtu.be/",
      "https://example.com/watch?v=3DUXXTvx3iI",
      "https://notyoutube.com/watch?v=3DUXXTvx3iI",
      "not a url"
    ].each do |url|
      assert_nil Article::YoutubeVideo.id_for(url), url
    end
  end

  test "reads the title, channel and thumbnail from oEmbed and the description from the watch page" do
    stub_oembed
    stub_request(:get, WATCH).with(headers: { "User-Agent" => Article::YoutubeVideo::PAGE_USER_AGENT })
      .to_return(status: 200, body: watch_page, headers: { "Content-Type" => "text/html" })

    video = Article::YoutubeVideo.new("3DUXXTvx3iI").load

    assert_equal "Has ChatGPT Just Changed the Way We Use Computers?", video.title
    assert_equal "The Weekly Spark", video.channel
    assert_equal "https://i.ytimg.com/vi/3DUXXTvx3iI/hqdefault.jpg", video.thumbnail_url
    assert_equal "2026-12-19T03:09:53-08:00", video.published_at
    assert_equal %(<p>OpenAI announced Skydive.</p><p>Links:<br><a href="https://example.com/a?b=1&amp;c=2">https://example.com/a?b=1&amp;c=2</a> &lt;3</p>), video.content_html
    assert_equal [ "https://i.ytimg.com/vi/3DUXXTvx3iI/maxresdefault.jpg", "https://i.ytimg.com/vi/3DUXXTvx3iI/hqdefault.jpg" ], video.thumbnail_urls
  end

  test "a page passed in without the video's data is fetched again" do
    stub_oembed
    stub_request(:get, WATCH).to_return(status: 200, body: watch_page, headers: { "Content-Type" => "text/html" })

    video = Article::YoutubeVideo.new("3DUXXTvx3iI").load("<html><head><title> - YouTube</title></head></html>")

    assert_includes video.content_html, "OpenAI announced Skydive."
    assert_includes video.fetched_page, "shortDescription"
  end

  test "a video without oEmbed takes its title and channel from the page" do
    stub_request(:get, OEMBED).to_return(status: 401, body: "Unauthorized")
    stub_request(:get, WATCH).to_return(status: 200, body: watch_page, headers: { "Content-Type" => "text/html" })

    video = Article::YoutubeVideo.new("3DUXXTvx3iI").load

    assert_equal "Has ChatGPT Just Changed the Way We Use Computers?", video.title
    assert_equal "The Weekly Spark", video.channel
    assert_equal "https://i.ytimg.com/vi/3DUXXTvx3iI/maxresdefault.jpg", video.thumbnail_url
  end

  test "a video neither oEmbed nor the page knows is an error" do
    stub_request(:get, OEMBED).to_return(status: 404, body: "Not Found")
    stub_request(:get, WATCH).to_return(status: 200, body: "<html><head><title> - YouTube</title></head></html>", headers: { "Content-Type" => "text/html" })

    error = assert_raises(Article::Fetcher::Error) { Article::YoutubeVideo.new("3DUXXTvx3iI").load }
    assert_equal Article::YoutubeVideo::NOT_FOUND, error.message
  end

  test "a video YouTube is slow or rate-limited on keeps that error, so it can be retried" do
    stub_request(:get, OEMBED).to_timeout
    stub_request(:get, WATCH).to_return(status: 429, body: "")

    error = assert_raises(Article::Fetcher::Error) { Article::YoutubeVideo.new("3DUXXTvx3iI").load }
    assert_equal "The site took too long to answer", error.message
    assert_equal :unreachable, Article.failure_kind_for(error.message)
  end

  test "a page an app sent of another video is not read" do
    stub_oembed
    stub_request(:get, WATCH).to_return(status: 200, body: watch_page, headers: { "Content-Type" => "text/html" })

    video = Article::YoutubeVideo.new("3DUXXTvx3iI").load(watch_page.gsub("3DUXXTvx3iI", "aridAl98gXc").sub("OpenAI announced Skydive.", "Another video."))

    assert_includes video.content_html, "OpenAI announced Skydive."
    assert video.fetched_page
  end

  private
    def stub_oembed
      stub_request(:get, OEMBED).to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: {
        title: "Has ChatGPT Just Changed the Way We Use Computers?", author_name: "The Weekly Spark",
        thumbnail_url: "https://i.ytimg.com/vi/3DUXXTvx3iI/hqdefault.jpg", type: "video", provider_name: "YouTube"
      }.to_json)
    end

    def watch_page
      <<~HTML
        <html><head>
          <title>Has ChatGPT Just Changed the Way We Use Computers? - YouTube</title>
          <meta property="og:title" content="Has ChatGPT Just Changed the Way We Use Computers?">
          <meta property="og:image" content="https://i.ytimg.com/vi/3DUXXTvx3iI/maxresdefault.jpg">
          <meta property="og:description" content="OpenAI announced Skydive.">
        </head><body>
          <span itemprop="author"><link itemprop="name" content="The Weekly Spark"></span>
          <meta itemprop="datePublished" content="2026-12-19T03:09:53-08:00">
          <script>var ytInitialPlayerResponse = {"videoDetails":{"videoId":"3DUXXTvx3iI","shortDescription":"OpenAI announced Skydive.\\n\\nLinks:\\nhttps://example.com/a?b=1\\u0026c=2 \\u003c3","ownerChannelName":"The Weekly Spark"}};</script>
        </body></html>
      HTML
    end
end
