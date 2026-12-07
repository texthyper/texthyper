require "test_helper"

class Article::XPostTest < ActiveSupport::TestCase
  URL = "https://x.com/thoreau/status/1862"

  test "reads the post the page is about, not the replies under it" do
    post = Article::XPost.find(x_post_page(text: "<span>Half the walk is but retracing our steps.</span>"), URL)

    assert_equal "Half the walk is but retracing our steps.", post.text
    assert_nil post.shared_url
    assert_equal "<p>Half the walk is but retracing our steps.</p>", post.to_html
  end

  test "a short post with one link shares that page, by its full address" do
    post = Article::XPost.find(x_post_page(text: "<span>Worth a read: </span>#{x_link("https://example.com/a-long-essay-on-walking")}"), URL)

    assert_equal "https://example.com/a-long-essay-on-walking", post.shared_url
    assert_includes post.quote_html, '<a href="https://example.com/a-long-essay-on-walking">example.com/a-long-…</a>'
    assert_includes post.quote_html, %(<footer><a href="#{URL}">Henry (@thoreau) on X</a>, December 6, 2026</footer>)
  end

  test "a link without its full address, or one to X's pictures, is not a page to follow" do
    post = Article::XPost.find(x_post_page(text: '<a href="https://t.co/abc">pic.x.com/abc</a>'), "https://twitter.com/thoreau/status/1862")
    assert_nil post.shared_url
    assert_nil Article::XPost.find(x_post_page(text: x_link("https://pic.x.com/abc")), URL).shared_url
  end

  test "mentions, hashtags and other posts are not pages to follow" do
    text = '<a href="/emerson">@emerson</a> <a href="/hashtag/walking">#walking</a> ' + x_link("https://x.com/emerson/status/1836")
    assert_nil Article::XPost.find(x_post_page(text: text), URL).shared_url
  end

  test "a post with several links, or a long one, is read for itself" do
    two = "#{x_link("https://example.com/one")} #{x_link("https://example.org/two", short: "https://t.co/def")}"
    assert_nil Article::XPost.find(x_post_page(text: two), URL).shared_url

    long = "<span>#{"word " * 81}</span>#{x_link("https://example.com/essay")}"
    assert_nil Article::XPost.find(x_post_page(text: long), URL).shared_url
  end

  test "escapes what the post says" do
    post = Article::XPost.find(x_post_page(text: "<span>1 &lt; 2 &amp; &lt;script&gt;</span>"), URL)
    assert_equal "<p>1 &lt; 2 &amp; &lt;script&gt;</p>", post.to_html
  end

  test "finds nothing on other pages, or on a post page without a text block" do
    assert_nil Article::XPost.find(x_post_page(text: "<span>Walking</span>"), "https://x.com/thoreau")
    assert_nil Article::XPost.find(x_post_page(text: "<span>Walking</span>"), "https://example.com/thoreau/status/1862")
    assert_nil Article::XPost.find(ArticleTestHelper::PAGE_HTML, URL)
  end
end
