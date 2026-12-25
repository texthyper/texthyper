require "test_helper"

class Article::ExtractionTest < ActiveSupport::TestCase
  setup do
    @article = Article.save_url(users(:marc), url: "https://example.com/essay")
  end

  test "fetches, extracts, sanitizes, archives images and marks the article ready" do
    stub_page("https://example.com/essay")
    stub_image("https://example.com/images/figure.png", content_type: "image/png")
    stub_image("https://example.com/images/lead.gif")

    extract(@article)
    @article.reload

    assert_equal "ready", @article.status
    assert_nil @article.error_message
    assert_equal "Walking", @article.title
    assert_equal "Henry David Thoreau", @article.author
    assert_equal "Standard Ebooks", @article.site_name
    assert_equal Time.utc(2023, 7, 1), @article.published_at
    assert_equal "For this is the secret of successful sauntering.", @article.excerpt
    assert_equal 16, @article.word_count
    assert_equal Digest::SHA256.hexdigest(@article.content_html), @article.content_version
    assert_includes @article.content_text, "Half the walk is but retracing our steps."
    assert_includes @article.original_html, "<title>Walking</title>"
    assert_equal "fetched", @article.original_source

    assert_equal 1, @article.images.count
    assert_match %r{<img src="/rails/active_storage/blobs/proxy/[^"]+/figure\.png" alt="A figure" loading="lazy">}, @article.content_html
    assert @article.lead_image.attached?
    assert_equal "lead.gif", @article.lead_image.filename.to_s
  end

  test "uses the html the client sent instead of fetching" do
    article = Article.save_url(users(:marc), url: "https://example.com/paywalled", html: PAGE_HTML)
    stub_image("https://example.com/images/figure.png", content_type: "image/png")
    stub_image("https://example.com/images/lead.gif")

    extract(article)

    assert_equal "ready", article.reload.status
    assert_equal "client", article.original_source
    assert_not_requested :get, "https://example.com/paywalled"
  end

  test "keeps a title the user gave" do
    article = Article.save_url(users(:marc), url: "https://example.com/titled", title: "My title")
    stub_page("https://example.com/titled")
    extract(article, extractor_result(lead_image_url: "", content_html: "<p>Body</p>"))
    assert_equal "My title", article.reload.title
  end

  test "an image that fails to download keeps its original url" do
    stub_page("https://example.com/essay")
    stub_request(:get, "https://example.com/images/figure.png").to_return(status: 404)
    stub_request(:get, "https://example.com/images/lead.gif").to_return(status: 500)

    extract(@article)

    assert_equal "ready", @article.reload.status
    assert_includes @article.content_html, 'src="https://example.com/images/figure.png"'
    assert_not @article.lead_image.attached?
  end

  test "an article deleted while an image downloads stops there and stores nothing more" do
    stub_page("https://example.com/essay")
    stub_image("https://example.com/images/figure.png", content_type: "image/png")
    stub_image("https://example.com/favicon.ico")
    stub_request(:get, "https://example.com/images/lead.gif").to_return do
      Article.find(@article.id).destroy!
      { status: 200, body: PIXEL_GIF, headers: { "Content-Type" => "image/gif" } }
    end

    assert_no_error_reported { extract(@article, extractor_result(favicon_url: "https://example.com/favicon.ico")) }

    left = ActiveStorage::Attachment.where(record_type: "Article", record_id: @article.id)
    assert_empty left.map { |attachment| [ attachment.name, attachment.blob.service.exist?(attachment.blob.key) ] }
    assert_not_requested :get, "https://example.com/favicon.ico"
  end

  test "a missing page comes from the Wayback Machine, with its lead image only" do
    @article.update!(saved_at: Time.utc(2012, 3, 4, 5, 6, 7))
    stub_page("https://example.com/essay", status: 404, body: "gone")
    stub_page("https://web.archive.org/web/20120304050607id_/https://example.com/essay")
    stub_image("https://web.archive.org/web/20120304050607im_/https://example.com/images/lead.gif")

    extract(@article, extractor_result(favicon_url: "https://example.com/favicon.ico"))
    @article.reload

    assert_equal "ready", @article.status
    assert_equal "wayback", @article.original_source
    assert_equal "https://example.com/essay", @article.url
    assert @article.lead_image.attached?
    assert_equal 0, @article.images.count
    assert_includes @article.content_html, 'src="https://example.com/images/figure.png"'
    assert_not_requested :get, %r{figure\.png|favicon\.ico}
  end

  test "a page that's gone with no Wayback copy fails the article with both reasons" do
    stub_page("https://example.com/essay", status: 404, body: "gone")
    stub_request(:get, %r{\Ahttps://web\.archive\.org/web/\d{14}id_/https://example\.com/essay\z}).to_return(status: 404)
    Article::Extraction.new(@article).run

    assert_equal "failed", @article.reload.status
    assert_equal "The page was not found (404), and the Wayback Machine has no copy", @article.error_message
    assert_equal "Page no longer exists", @article.failure_reason
    assert_not @article.wayback_worth_trying?
  end

  test "keeps the site's reason when the Wayback Machine doesn't answer" do
    stub_page("https://example.com/essay", status: 403, body: "denied")
    stub_request(:get, %r{\Ahttps://web\.archive\.org/}).to_timeout
    Article::Extraction.new(@article).run

    assert_equal "failed", @article.reload.status
    assert_equal "The site answered 403", @article.error_message
    assert @article.wayback_worth_trying?
  end

  test "a busy Wayback Machine keeps the article pending and tries again later" do
    stub_page("https://example.com/essay", status: 404, body: "gone")
    stub_request(:get, %r{\Ahttps://web\.archive\.org/}).to_return(status: 429)

    assert_enqueued_with(job: ArticleExtractionJob) { ArticleExtractionJob.perform_now(@article) }
    assert_equal "pending", @article.reload.status
  end

  test "a Wayback Machine that stays busy fails the article with the site's reason" do
    stub_page("https://example.com/essay", status: 404, body: "gone")
    stub_request(:get, %r{\Ahttps://web\.archive\.org/}).to_return(status: 429)

    job = ArticleExtractionJob.new(@article)
    job.exception_executions = { "[Article::Wayback::Busy]" => 9 }
    job.perform_now

    assert_equal "failed", @article.reload.status
    assert_equal "The page was not found (404)", @article.error_message
    assert @article.wayback_worth_trying?
  end

  test "a non-html response fails the article without asking the Wayback Machine" do
    stub_page("https://example.com/essay", body: "%PDF-1.4", content_type: "application/pdf")
    Article::Extraction.new(@article).run

    assert_equal "failed", @article.reload.status
    assert_equal "Not a web page (application/pdf)", @article.error_message
    assert_not_requested :get, %r{web\.archive\.org}
  end

  test "an extractor error fails the article and retry puts it back to pending" do
    stub_page("https://example.com/essay")
    Article::Extraction.new(@article, extractor: ->(*) { raise Article::Extractor::Error, "Nothing extractable" }).run
    assert_equal "failed", @article.reload.status
    assert_equal "Nothing extractable", @article.error_message

    assert_enqueued_with(job: ArticleExtractionJob) { @article.retry_extraction }
    assert_equal "pending", @article.reload.status
  end

  test "a page too long to store fails the article instead of raising" do
    stub_page("https://example.com/essay")
    words = (1..200_000).map { "word#{it}" }.join(" ")
    extract(@article, extractor_result(lead_image_url: "", content_html: "<p>#{words}</p>"))

    assert_equal "failed", @article.reload.status
    assert_match "string is too long for tsvector", @article.error_message
    assert_nil @article.content_html
    assert_not @article.wayback_worth_trying?
  end

  test "the real extractor turns the fixture page into an article" do
    skip "node is not installed" unless system("node --version > /dev/null 2>&1")

    result = Article::Extractor.call(PAGE_HTML, "https://example.com/essay")
    assert_equal "Walking", result["title"]
    assert_equal "Henry David Thoreau", result["author"]
    assert_includes result["content_html"], "then you are ready for a walk"
    assert_includes result["content_html"], "<pre>"
    assert_not_includes result["content_html"], "Copyright"
    assert_operator result["word_count"], :>, 150
  end

  test "the real extractor keeps what a Pandoc page loses in Defuddle: table headings and short link sections" do
    skip "node is not installed" unless system("node --version > /dev/null 2>&1")

    content = Article::Extractor.call(pandoc_page, "https://example.com/essay")["content_html"]
    assert_match %r{<th>\s*<p>Metric</p>\s*</th>}, content
    assert_includes content, "Editions"
    assert_includes content, "the Standard Ebooks edition"
    assert_includes content, "<sub>", "gwern.net's rules stay on gwern.net"
  end

  test "the real extractor drops gwern.net's years-ago and inflation annotations and its script-loaded sections" do
    skip "node is not installed" unless system("node --version > /dev/null 2>&1")

    text = Article::Sanitizer.text_of(Article::Extractor.call(pandoc_page, "https://gwern.net/essay")["content_html"])
    assert_includes text, "A notebook of 1862 held the lectures of 1851–1862 and cost $3."
    assert_not_includes text, "Backlinks"
  end

  test "the real extractor keeps a formula's alignment and its empty cells and spacers" do
    skip "node is not installed" unless system("node --version > /dev/null 2>&1")

    formula = '<math display="block"><mtable><mtr><mtd class="mwe-math-columnalign-r"><mi>s</mi></mtd><mtd class="mwe-math-columnalign-l"><mo>=</mo><mi>a</mi><mspace width="1em"></mspace><mi>b</mi></mtd></mtr>' \
      '<mtr><mtd class="mwe-math-columnalign-r"></mtd><mtd class="mwe-math-columnalign-l"><mo>=</mo><mi>c</mi></mtd></mtr></mtable></math>'
    page = pandoc_page.sub("<p>A notebook", "<p>The distance is #{formula}</p><p>A notebook")
    content = Article::Sanitizer.sanitize(Article::Extractor.call(page, "https://example.com/essay")["content_html"]).gsub(/>\s+</, "><")
    assert_includes content, '<mtr><mtd columnalign="right"></mtd><mtd columnalign="left"><mo>=</mo><mi>c</mi></mtd></mtr>'
    assert_includes content, '<mspace width="1em"></mspace>'
    assert_no_match(/\p{Co}/, content)
  end

  test "the real extractor typesets TeX a page leaves for MathJax, and keeps what it cannot read as text" do
    skip "node is not installed" unless system("node --version > /dev/null 2>&1")

    page = pandoc_page.sub("<title>", '<script src="https://cdn.jsdelivr.net/npm/mathjax@3/es5/tex-mml-chtml.js"></script><title>')
      .sub("<p>A notebook", '<p>The area is $a^2 + b^2$ and \\(\\frac{1}{0\\) is not. Aligned: $$\\begin{align}a&=b\\\\\\\\c&=d\\end{align}$$ here.</p><p>A notebook')
    content = Article::Sanitizer.sanitize(Article::Extractor.call(page, "https://example.com/essay")["content_html"])
    assert_includes content, "<msup><mi>a</mi><mn>2</mn></msup><mo>+</mo>"
    assert_includes content, '\frac{1}{0 is not.'
    assert_includes content, '<mtd columnalign="right"><mi>a</mi></mtd>'
  end

  test "a post on X that shares a link becomes the linked page, with the post quoted above it" do
    article = Article.save_url(users(:marc), url: "https://x.com/thoreau/status/1862?s=12", title: "Henry (@thoreau) on X")
    stub_page(article.url, body: x_post_page(text: "<span>I'm enjoying this essay. </span>#{x_link("https://example.com/essay")}"))
    stub_page("https://example.com/essay")
    stub_image("https://example.com/images/figure.png", content_type: "image/png")
    stub_image("https://example.com/images/lead.gif")

    extract_by_url(article, article.url => extractor_result(title: "Henry (@thoreau) on X", content_html: "<h2>Log in or sign up for X</h2>"))
    article.reload

    assert_equal "ready", article.status
    assert_equal "https://x.com/thoreau/status/1862?s=12", article.url
    assert_equal "Walking", article.title
    assert_equal "Henry David Thoreau", article.author
    assert_equal "Standard Ebooks", article.site_name
    assert_includes article.original_html, "Log in or sign up for X"
    assert_not_includes article.content_html, "Log in or sign up"
    assert article.content_html.start_with?(
      "<blockquote><p>I'm enjoying this essay. " \
      '<a href="https://example.com/essay" rel="noopener noreferrer" target="_blank">example.com/essay</a></p>' \
      '<footer><a href="https://x.com/thoreau/status/1862?s=12" rel="noopener noreferrer" target="_blank">Henry (@thoreau) on X</a>, December 6, 2026</footer></blockquote><hr>' \
      "<p>For this is the secret of successful sauntering.</p>"
    ), article.content_html
    assert_match %r{<img src="/rails/active_storage/blobs/proxy/[^"]+/figure\.png"}, article.content_html
  end

  test "a post on X without a link is the article itself, not the login panel" do
    article = Article.save_url(users(:marc), url: "https://x.com/thoreau/status/1862")
    stub_page(article.url, body: x_post_page(text: "<span>Half the walk is but\nretracing our steps.</span>", images: [ "https://pbs.twimg.com/media/walk?format=jpg&amp;name=large" ]))
    stub_image("https://pbs.twimg.com/media/walk?format=jpg&name=large", content_type: "image/jpeg")

    extract(article, extractor_result(title: "Henry (@thoreau) on X", lead_image_url: "", content_html: "<h2>Log in or sign up for X</h2>"))
    article.reload

    assert_equal "Henry (@thoreau) on X", article.title
    assert_equal "Half the walk is but retracing our steps.", article.excerpt
    assert_match %r{\A<p>Half the walk is but<br>retracing our steps.</p><figure><img src="/rails/active_storage/[^"]+" alt="" loading="lazy"></figure>\z}, article.content_html
  end

  test "a post on X saves even when the extractor finds nothing on its page" do
    article = Article.save_url(users(:marc), url: "https://x.com/thoreau/status/1862")
    stub_page(article.url, body: x_post_page(text: "<span>Half the walk is but retracing our steps.</span>"))

    Article::Extraction.new(article, extractor: ->(_html, _url) { raise Article::Extractor::Error, "Nothing extractable" }).run

    assert_equal "ready", article.reload.status
    assert_equal "<p>Half the walk is but retracing our steps.</p>", article.content_html
  end

  test "a post on X whose link can't be fetched is the article itself" do
    article = Article.save_url(users(:marc), url: "https://x.com/thoreau/status/1862")
    stub_page(article.url, body: x_post_page(text: "<span>I'm enjoying this essay. </span>#{x_link("https://example.com/essay")}"))
    stub_page("https://example.com/essay", status: 403, body: "no")

    extract(article, extractor_result(title: "Henry (@thoreau) on X", lead_image_url: "", content_html: "<h2>Log in or sign up for X</h2>"))
    article.reload

    assert_equal "ready", article.status
    assert_equal "Henry (@thoreau) on X", article.title
    assert_equal %(<p>I'm enjoying this essay. <a href="https://example.com/essay" rel="noopener noreferrer" target="_blank">example.com/essay</a></p>), article.content_html
  end

  test "a Google Doc is read from its plain view, not the editor" do
    article = Article.save_url(users(:marc), url: "https://docs.google.com/document/u/0/d/1vBNgz7XNOkUkIKA5IeGlQ90aeJukh0ZWmTkOMN91SiI/edit?tab=t.0")
    stub_page("https://docs.google.com/document/d/1vBNgz7XNOkUkIKA5IeGlQ90aeJukh0ZWmTkOMN91SiI/mobilebasic", body: google_doc_page)

    extract_by_url(article, article.url => extractor_result(title: "Walking", lead_image_url: "", content_html: "<p>Half the walk is but retracing our steps.</p>"))
    article.reload

    assert_equal "ready", article.status
    assert_equal "Walking", article.title
    assert_equal "fetched", article.original_source
    assert_includes article.original_html, "doc-content"
  end

  test "a Google Doc's editor page from the extension is replaced by the Doc's text, under the Doc's own title" do
    article = Article.save_url(users(:marc), url: "https://docs.google.com/document/d/1-3hlokizhGPhnOqNg5ZilQ-1XnVux9t1/edit", title: "Walking - Google Docs", html: google_doc_editor_page)
    stub_page("https://docs.google.com/document/d/1-3hlokizhGPhnOqNg5ZilQ-1XnVux9t1/mobilebasic", body: google_doc_page)
    pages = []

    Article::Extraction.new(article, extractor: ->(html, _url) { pages << html; extractor_result(title: "Walking", lead_image_url: "", content_html: "<p>Half the walk is but retracing our steps.</p>") }).run
    article.reload

    assert_equal [ google_doc_page ], pages
    assert_equal "ready", article.status
    assert_equal "Walking", article.title
    assert_equal "fetched", article.original_source
  end

  test "a Google Doc's text the extension sent is kept" do
    article = Article.save_url(users(:marc), url: "https://docs.google.com/document/d/1-3hlokizhGPhnOqNg5ZilQ-1XnVux9t1/edit", html: google_doc_page)

    extract(article, extractor_result(lead_image_url: "", content_html: "<p>Half the walk is but retracing our steps.</p>"))

    assert_equal "ready", article.reload.status
    assert_equal "client", article.original_source
    assert_not_requested :get, %r{docs\.google\.com}
  end

  test "a private Google Doc fails with how to save it, without asking the Wayback Machine" do
    article = Article.save_url(users(:marc), url: "https://docs.google.com/document/d/1a01tK4xx_cppQ9-0KtA9PD1ozlD1CN3RNDYX-1dxCIg/edit?usp=sharing")
    stub_page("https://docs.google.com/document/d/1a01tK4xx_cppQ9-0KtA9PD1ozlD1CN3RNDYX-1dxCIg/mobilebasic", status: 401, body: "sign in")

    extract(article)
    article.reload

    assert_equal "failed", article.status
    assert_equal Article::GoogleDoc::PRIVATE, article.error_message
    assert_not article.wayback_worth_trying?
    assert_not_requested :get, %r{web\.archive\.org}
  end

  test "a Google Doc answered with a sign-in page fails as private" do
    article = Article.save_url(users(:marc), url: "https://docs.google.com/document/d/1a01tK4xx_cppQ9-0KtA9PD1ozlD1CN3RNDYX-1dxCIg/edit")
    stub_page("https://docs.google.com/document/d/1a01tK4xx_cppQ9-0KtA9PD1ozlD1CN3RNDYX-1dxCIg/mobilebasic", body: "<html><title>Sign in - Google Accounts</title><form>Email</form></html>")

    extract(article)

    assert_equal "failed", article.reload.status
    assert_equal Article::GoogleDoc::PRIVATE, article.error_message
  end

  test "a Google Doc Google turns away is blocked, not private, and never comes from the Wayback Machine" do
    article = Article.save_url(users(:marc), url: "https://docs.google.com/document/d/1a01tK4xx_cppQ9-0KtA9PD1ozlD1CN3RNDYX-1dxCIg/edit")
    stub_page("https://docs.google.com/document/d/1a01tK4xx_cppQ9-0KtA9PD1ozlD1CN3RNDYX-1dxCIg/mobilebasic", status: 403, body: "unusual traffic")

    extract(article)
    assert_equal "failed", article.reload.status
    assert article.blocked?

    Article::Extraction.new(article, extractor: ->(*) { extractor_result }, wayback_only: true).run
    assert_equal "failed", article.reload.status
    assert_not_requested :get, %r{web\.archive\.org}
  end

  test "the job leaves an article alone that another job finished" do
    @article.update!(status: "ready")
    ArticleExtractionJob.perform_now(@article)
    assert_equal "ready", @article.reload.status
    assert_not_requested :get, "https://example.com/essay"
  end

  test "the job runs the extraction" do
    skip "node is not installed" unless system("node --version > /dev/null 2>&1")
    stub_page("https://example.com/essay")
    stub_image("https://example.com/images/figure.png", content_type: "image/png")
    stub_image("https://example.com/images/lead.gif")
    stub_image("https://example.com/favicon.ico", content_type: "image/png")
    ArticleExtractionJob.perform_now(@article)
    assert_equal "ready", @article.reload.status
    assert_equal "Walking", @article.title
    assert @article.favicon.attached?
  end

  test "a YouTube video gets its title, channel and thumbnail, and its description as the text" do
    article = Article.save_url(users(:marc), url: "https://youtu.be/3DUXXTvx3iI?si=abc")
    stub_request(:get, %r{\Ahttps://www\.youtube\.com/oembed\?}).to_return(status: 200, headers: { "Content-Type" => "application/json" },
      body: { title: "Walking", author_name: "Thoreau Reads", thumbnail_url: "https://i.ytimg.com/vi/3DUXXTvx3iI/hqdefault.jpg" }.to_json)
    stub_page("https://www.youtube.com/watch?v=3DUXXTvx3iI", body: %(<html><script>{"shortDescription":"Half the walk is but retracing our steps."}</script></html>))
    stub_request(:get, "https://i.ytimg.com/vi/3DUXXTvx3iI/maxresdefault.jpg").to_return(status: 404)
    stub_image("https://i.ytimg.com/vi/3DUXXTvx3iI/hqdefault.jpg", content_type: "image/jpeg")

    Article::Extraction.new(article, extractor: ->(*) { flunk "a video isn't extracted" }).run
    article.reload

    assert_equal "ready", article.status
    assert_equal "Walking", article.title
    assert_equal "Thoreau Reads", article.author
    assert_equal "YouTube", article.site_name
    assert_equal "<p>Half the walk is but retracing our steps.</p>", article.content_html
    assert_equal 8, article.word_count
    assert_equal "https://i.ytimg.com/vi/3DUXXTvx3iI/hqdefault.jpg", article.lead_image_url
    assert article.lead_image.attached?
    assert_equal "3DUXXTvx3iI", article.youtube_video_id
  end

  test "a YouTube video that is gone fails with a reason" do
    article = Article.save_url(users(:marc), url: "https://www.youtube.com/watch?v=3DUXXTvx3iI")
    stub_request(:get, %r{\Ahttps://www\.youtube\.com/oembed\?}).to_return(status: 404)
    stub_page("https://www.youtube.com/watch?v=3DUXXTvx3iI", body: "<html><title> - YouTube</title></html>")

    extract(article)

    assert_equal "failed", article.reload.status
    assert_equal Article::YoutubeVideo::NOT_FOUND, article.error_message
  end

  private
    def google_doc_editor_page
      <<~HTML
        <html><head><title>Walking - Google Docs</title></head>
        <body><div id="docs-editor"><div class="kix-appview-editor"><div class="kix-page"><canvas></canvas></div></div></div>
        <div>1 2 3 4 5 6 7 8 9 10</div><p>Screen reader support enabled.</p></body></html>
      HTML
    end

    def google_doc_page
      <<~HTML
        <html><head><title>Walking</title></head>
        <body><div class="doc-content"><p>I wish to speak a word for Nature.</p><p>Half the walk is but retracing our steps.</p></div></body></html>
      HTML
    end

    # A page as Pandoc writes it (sections around headings, a "header" row
    # in tables), with the annotations gwern.net adds to its text.
    def pandoc_page
      <<~HTML
        <!doctype html>
        <html lang="en">
          <head><title>Walking</title></head>
          <body>
            <main>
              <article>
                <div id="markdownBody">
                  <p>I wish to speak a word for Nature, for absolute freedom and wildness, as contrasted with a freedom and culture merely civil, to regard man as an inhabitant, or a part and parcel of Nature, rather than a member of society.</p>
                  <p>A notebook of <span class="date-range">1862<sub><span title="1862 was 164 years ago.">164ya</span></sub></span> held the lectures of <span class="date-range" title="The date range 1851–1862 lasted 11 years.">1851<span class="subsup"><sup>–</sup><sub>11</sub></span>1862<sub><span title="1862 was 164 years ago.">164ya</span></sub></span> and cost <span class="inflation-adjusted" title="from nominal $3 in 1862">$94.10<span class="subsup"><sup>$3</sup><sub>1862</sub></span></span>.</p>
                  <section id="sauntering" class="level1">
                    <h1><a href="#sauntering">Sauntering</a></h1>
                    <p>I have met with but one or two persons in the course of my life who understood the art of Walking, that is, of taking walks, who had a genius, so to speak, for sauntering. If you are ready to leave father and mother, and brother and sister, and wife and child and friends, and never see them again, then you are ready for a walk.</p>
                    <section id="editions" class="level2">
                      <h2><a href="#editions">Editions</a></h2>
                      <ul>
                        <li><p><a href="https://standardebooks.org/ebooks/henry-david-thoreau/essays">the Standard Ebooks edition</a></p></li>
                        <li><p><a href="https://www.gutenberg.org/ebooks/1022">Project Gutenberg</a></p></li>
                        <li><p><a href="https://en.wikisource.org/wiki/Walking">Wikisource</a></p></li>
                        <li><p><a href="https://archive.org/details/walking00thor">Internet Archive</a></p></li>
                      </ul>
                    </section>
                  </section>
                  <section id="vicinity" class="level1">
                    <h1><a href="#vicinity">My Vicinity</a></h1>
                    <p>My vicinity affords many good walks; and though for so many years I have walked almost every day, and sometimes for several days together, I have not yet exhausted them. An absolutely new prospect is a great happiness, and I can still get this any afternoon.</p>
                    <table>
                      <thead>
                        <tr class="header"><th style="text-align: left;"><p>Metric</p></th><th><p>Afternoon</p></th></tr>
                      </thead>
                      <tbody>
                        <tr class="odd"><td><p>Miles walked</p></td><td><p>Ten</p></td></tr>
                        <tr class="even"><td><p>Hours out of doors</p></td><td><p>Four</p></td></tr>
                      </tbody>
                    </table>
                  </section>
                  <section id="backlinks-section" class="level1">
                    <h1><a href="#backlinks-section">Backlinks</a></h1>
                    <a id="backlinks" href="/metadata/annotation/backlink/walking.html">[Backlinks (what links here)]</a>
                  </section>
                </div>
              </article>
            </main>
          </body>
        </html>
      HTML
    end
end
