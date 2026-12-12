require "test_helper"

class Article::FetcherTest < ActiveSupport::TestCase
  test "fetches a page on a public address" do
    stub_page "https://example.com/post"
    assert_includes Article::Fetcher.fetch_page("https://example.com/post").body, "Copyright"
  end

  test "refuses internal addresses written into the URL" do
    %w[http://127.0.0.1/ http://localhost:3000/ http://10.0.0.5/admin http://169.254.169.254/latest/meta-data
       http://192.168.1.1/ http://[::1]/ http://[::ffff:127.0.0.1]/ http://[fd00::1]/ http://0.0.0.0/].each do |url|
      with_resolver("localhost" => [ "127.0.0.1", "::1" ]) do
        error = assert_raises(Article::Fetcher::Error, url) { Article::Fetcher.fetch_page(url) }
        assert_match(/not a public address/, error.message)
      end
    end
  end

  test "refuses a host whose DNS answers include an internal address" do
    with_resolver("internal.example" => [ "93.184.215.14", "10.1.2.3" ]) do
      error = assert_raises(Article::Fetcher::Error) { Article::Fetcher.fetch_page("https://internal.example/") }
      assert_match(/not a public address/, error.message)
    end
  end

  test "refuses a redirect to an internal address" do
    stub_request(:get, "https://example.com/go").to_return(status: 302, headers: { "Location" => "http://169.254.169.254/latest/meta-data" })
    error = assert_raises(Article::Fetcher::Error) { Article::Fetcher.fetch_page("https://example.com/go") }
    assert_match(/not a public address/, error.message)
  end

  test "follows redirects between public addresses, up to a limit" do
    stub_request(:get, "https://example.com/old").to_return(status: 301, headers: { "Location" => "/new" })
    stub_page "https://example.com/new"
    assert_includes Article::Fetcher.fetch_page("https://example.com/old").body, "Copyright"

    stub_request(:get, "https://example.com/loop").to_return(status: 302, headers: { "Location" => "/loop" })
    error = assert_raises(Article::Fetcher::Error) { Article::Fetcher.fetch_page("https://example.com/loop") }
    assert_equal "Too many redirects", error.message
  end

  test "follows a page that only refreshes to another, as open.substack.com links are" do
    stub_request(:get, "https://open.substack.com/pub/notboring/p/dose").to_return(status: 200, headers: { "Content-Type" => "text/html" }, body: <<~HTML)
      <head><noscript><META http-equiv="refresh" content="0;URL=https://www.notboring.co/p/dose?r=1&#38;triedRedirect=true"></noscript><title>https://www.notboring.co/p/dose</title></head><script>location.replace("https://www.notboring.co/p/dose?r=1&triedRedirect=true")</script>
    HTML
    stub_page "https://www.notboring.co/p/dose?r=1&triedRedirect=true"

    assert_includes Article::Fetcher.fetch_page("https://open.substack.com/pub/notboring/p/dose").body, "Copyright"
  end

  test "keeps a page with text of its own that also refreshes" do
    stub_request(:get, "https://example.com/live").to_return(status: 200, headers: { "Content-Type" => "text/html" }, body: <<~HTML)
      <html><head><meta http-equiv="refresh" content="0;url=/elsewhere"></head><body><p>Live scores</p></body></html>
    HTML

    assert_includes Article::Fetcher.fetch_page("https://example.com/live").body, "Live scores"
  end

  test "connects to the address it checked" do
    stub_page "https://example.com/post"
    http = nil
    build = Net::HTTP.method(:new)
    with_resolver("example.com" => [ "93.184.215.34" ]) do
      Net::HTTP.stub(:new, ->(*args) { http = build.call(*args) }) do
        Article::Fetcher.fetch_page("https://example.com/post")
      end
    end
    assert_equal "93.184.215.34", http.ipaddr
  end

  test "caps the size" do
    stub_request(:get, "https://example.com/huge.png").to_return(status: 200, body: "x" * (Article::Fetcher::IMAGE_MAX_BYTES + 1), headers: { "Content-Type" => "image/png" })
    error = assert_raises(Article::Fetcher::Error) { Article::Fetcher.fetch_image("https://example.com/huge.png") }
    assert_match(/Too large/, error.message)
  end

  private
    def with_resolver(answers)
      original = Article::Fetcher.resolver
      Article::Fetcher.resolver = ->(host) { answers.fetch(host) { original.call(host) } }
      yield
    ensure
      Article::Fetcher.resolver = original
    end
end
