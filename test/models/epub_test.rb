require "test_helper"

class EpubTest < ActiveSupport::TestCase
  setup do
    @article = articles(:emerson)
    @article.images.attach(io: StringIO.new(ArticleTestHelper::PIXEL_GIF), filename: "figure.gif", content_type: "image/gif")
    blob = @article.images.first.blob
    path = Rails.application.routes.url_helpers.rails_service_blob_proxy_path(blob.signed_id, blob.filename)
    @article.update_columns(content_html: @article.content_html + %(<figure><img src="#{path}" alt="A figure" loading="lazy"></figure><p>Remote&nbsp;image:</p><img src="https://example.com/remote.png"><p>Done<br>here.</p>))
  end

  def unzip(bytes)
    files = {}
    Zip::File.open_buffer(bytes) { |zip| zip.each { |entry| files[entry.name] = entry.get_input_stream.read } }
    files
  end

  test "a single article is a valid package with its images" do
    epub = Epub.new(@article)
    assert_equal "self-reliance-from-essays-first-series.epub", epub.filename
    files = unzip(epub.to_s)
    assert_equal "mimetype", files.keys.first
    assert_equal "application/epub+zip", files["mimetype"]
    assert_includes files["OEBPS/content.opf"], "<dc:title>Self-Reliance (From Essays, First Series)</dc:title>"
    assert_includes files["OEBPS/content.opf"], "<dc:creator>Ralph Waldo Emerson</dc:creator>"
    assert_includes files["OEBPS/content.opf"], %(media-type="image/gif")
    chapter = files["OEBPS/chapter-1.xhtml"]
    document = Nokogiri::XML(chapter) { |config| config.strict }
    assert_empty document.errors
    assert_match %r{src="images/1-[a-z0-9]+\.gif"}, chapter
    assert_not_includes chapter, "example.com/remote.png"
    assert_not_includes chapter, "loading="
    assert_not_includes chapter, "&nbsp;"
    assert_equal 1, files.keys.count { |name| name.start_with?("OEBPS/images/") }
  end

  test "a chapter with formulas is well-formed and declared in the package" do
    @article.update_columns(content_html: %(<p>So <span data-formula=""><math display="block"><msup><mi>a</mi><mn>2</mn></msup><mspace width="1em"></mspace></math></span></p>))
    files = unzip(Epub.new([ @article, articles(:stevenson) ]).to_s)
    document = Nokogiri::XML(files["OEBPS/chapter-1.xhtml"]) { |config| config.strict }
    assert_equal "a2", document.at_xpath("//m:math/m:msup", m: Article::Sanitizer::MATH_NAMESPACE).text
    assert_includes files["OEBPS/content.opf"], %(<item id="chapter-1" href="chapter-1.xhtml" media-type="application/xhtml+xml" properties="mathml"/>)
    assert_includes files["OEBPS/content.opf"], %(<item id="chapter-2" href="chapter-2.xhtml" media-type="application/xhtml+xml"/>)
  end

  test "a digest has one chapter per article" do
    epub = Epub.new([ @article, articles(:stevenson) ])
    files = unzip(epub.to_s)
    assert_match(/\ATexthyper digest, /, epub.title)
    assert_equal "Texthyper", epub.creator
    assert files.key?("OEBPS/chapter-2.xhtml")
    assert_includes files["OEBPS/nav.xhtml"], "An Apology for Idlers"
    assert_includes files["OEBPS/toc.ncx"], %(playOrder="2")
  end

  test "highlights markdown" do
    markdown = @article.highlights_markdown
    assert_includes markdown, "## Self-Reliance"
    assert_includes markdown, "> The sentiment they instil is of more value than any thought they may contain.\n\n    The whole chapter in one line."
    assert_includes markdown, "> original and not conventional"
  end
end
