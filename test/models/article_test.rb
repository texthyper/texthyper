require "test_helper"

class ArticleTest < ActiveSupport::TestCase
  setup { @marc = users(:marc) }

  test "normalizes urls: scheme, host case, fragment, tracking parameters" do
    assert_equal "https://example.com/post", Article.normalize_url("Example.com/post#section")
    assert_equal "https://example.com/post?id=3", Article.normalize_url("https://EXAMPLE.com/post?utm_source=x&id=3&fbclid=abc")
    assert_equal "https://example.com/", Article.normalize_url("https://example.com")
    assert_equal "not a url", Article.normalize_url("not a url")
  end

  test "save_url creates a pending article and enqueues extraction" do
    assert_enqueued_with(job: ArticleExtractionJob) do
      article = Article.save_url(@marc, url: "https://example.com/new?utm_campaign=x", tags: "python, to-share")
      assert article.persisted?
      assert_equal "https://example.com/new", article.url
      assert_equal "pending", article.status
      assert_equal "example.com", article.domain
      assert_equal "fetched", article.original_source
      assert_in_delta Time.current, article.saved_at, 5
      assert_equal %w[python to-share], article.tag_names
    end
  end

  test "save_url records where the article was first saved from" do
    article = Article.save_url(@marc, url: "https://example.com/new", via: "web")
    Article.save_url(@marc, url: "https://example.com/new", via: "mcp", via_app: "Claude")
    assert_equal "web", article.reload.saved_via
    assert_nil article.saved_via_app

    existing = articles(:emerson)
    Article.save_url(@marc, url: existing.url, via: "web")
    assert_nil existing.reload.saved_via
  end

  test "saved_via has to be a known one" do
    assert_not Article.save_url(@marc, url: "https://example.com/new", via: "fax").persisted?
  end

  test "save_url keeps client html for the archive" do
    article = Article.save_url(@marc, url: "https://example.com/paywalled", html: "<html><body>Full text</body></html>", title: "Given title")
    assert_equal "client", article.original_source
    assert_equal "<html><body>Full text</body></html>", article.original_html
    assert_equal "Given title", article.title
  end

  test "save_url with the page from the client retries an article that failed" do
    failed = articles(:failed)
    assert_enqueued_with(job: ArticleExtractionJob, args: [ failed ]) do
      assert_equal failed, Article.save_url(@marc, url: failed.url, html: "<html><body>Full text</body></html>")
    end
    failed.reload
    assert failed.pending?
    assert_equal "client", failed.original_source
    assert_includes failed.original_html, "Full text"
  end

  test "save_url with the page from the client takes a pending article out of the import's line" do
    pending = articles(:pending)
    130.times { @marc.reserve_extraction(:bulk) }
    assert_enqueued_with(job: ArticleExtractionJob, args: [ pending ], at: nil) do
      Article.save_url(@marc, url: pending.url, html: "<html><body>Full text</body></html>")
    end
    assert pending.reload.pending?
    assert_includes pending.original_html, "Full text"
  end

  test "save_url without a page takes a pending article out of the import's line" do
    assert_enqueued_with(job: ArticleExtractionJob, args: [ articles(:pending) ], at: nil) do
      Article.save_url(@marc, url: articles(:pending).url)
    end
  end

  test "save_url past the burst waits its turn" do
    freeze_time
    120.times { @marc.reserve_extraction(:save) }
    assert_enqueued_with(job: ArticleExtractionJob, at: 10.seconds.from_now) do
      Article.save_url(@marc, url: "https://example.com/one-too-many")
    end
  end

  test "save_url returns the existing article for a url already saved" do
    existing = articles(:emerson)
    assert_no_difference "Article.count" do
      assert_no_enqueued_jobs do
        article = Article.save_url(@marc, url: existing.url + "#top", folder: folders(:video))
        assert_equal existing, article
        assert_equal folders(:video), article.reload.folder
      end
    end
  end

  test "url must be a web address and unique per user" do
    assert_not @marc.articles.new(url: "ftp://example.com/x").valid?
    assert_not @marc.articles.new(url: "nonsense").valid?
    assert_not @marc.articles.new(url: articles(:emerson).url).valid?
    assert users(:other).articles.new(url: articles(:emerson).url).valid?
  end

  test "folder must belong to the same user" do
    article = @marc.articles.new(url: "https://example.com/f", folder: folders(:others_folder))
    assert_not article.valid?
    assert_includes article.errors[:folder], "must be yours"
  end

  test "reading time rounds up at 250 words a minute, at least a minute" do
    assert_equal 44, articles(:emerson).reading_time
    assert_equal 1, Article.new(word_count: 0).reading_time
    assert_equal 1, Article.new(word_count: 100).reading_time
  end

  test "failure_reason puts the fetcher's message in plain words" do
    {
      "The page was not found (404)" => "Page no longer exists",
      "The page was not found (404), and the Wayback Machine has no copy" => "Page no longer exists",
      "The site answered 410" => "Page no longer exists",
      "The site answered 403" => "Site blocked us",
      "The site answered 429" => "Site blocked us",
      "The site took too long to answer" => "Site unreachable",
      "Could not reach the site (no address)" => "Site unreachable",
      "The site answered 522" => "Site unreachable",
      "Could not reach the site (not a web address)" => "Couldn't save",
      "Not a web page (application/pdf)" => "Couldn't save",
      nil => "Couldn't save"
    }.each do |message, reason|
      assert_equal reason, Article.new(status: "failed", error_message: message).failure_reason, message
    end
  end

  test "wayback_worth_trying? until the Wayback Machine has been asked" do
    assert Article.new(status: "failed", error_message: "The page was not found (404)").wayback_worth_trying?
    assert_not Article.new(status: "failed", error_message: "The page was not found (404), and the Wayback Machine has no copy").wayback_worth_trying?
    assert_not Article.new(status: "failed", error_message: "Not a web page (application/pdf)").wayback_worth_trying?
    assert_not Article.new(status: "ready").wayback_worth_trying?
  end

  test "like, unlike, archive, unarchive" do
    article = articles(:emerson)
    article.like
    assert article.liked?
    assert_in_delta Time.current, article.liked_at, 5
    article.unlike
    assert_not article.reload.liked?
    assert_nil article.liked_at

    article.archive
    assert article.archived?
    assert_not Article.unread.exists?(article.id)
    article.unarchive
    assert Article.unread.exists?(article.id)
  end

  test "tag_names= replaces tags, reusing existing ones case-insensitively" do
    article = articles(:stevenson)
    assert_difference "Tag.count", 1 do
      article.tag_names = [ "Management", "#New Tag" ]
    end
    assert_equal [ "management", "New Tag" ], article.tag_names
    assert_equal tags(:management), article.tags.find_by(name: "management")

    article.tag_names = []
    assert_empty article.reload.tag_names
  end

  test "tagging bumps the revision so sync clients see it" do
    article = articles(:stevenson)
    before = article.revision
    article.add_tag("fresh")
    assert_operator article.reload.revision, :>, before
    article.remove_tag(article.tags.first)
    assert_operator article.reload.revision, :>, before
  end

  test "scopes: unread, liked, archived, folder, tag, sorted" do
    assert_equal [ articles(:pending), articles(:failed), articles(:stevenson), articles(:emerson) ], @marc.articles.unread.sorted(:newest).to_a
    assert_equal [ articles(:emerson), articles(:stevenson), articles(:failed), articles(:pending) ], @marc.articles.unread.sorted(:oldest).to_a
    assert_equal articles(:emerson), @marc.articles.unread.sorted(:longest).first
    assert_equal [ articles(:stevenson), articles(:archived) ], @marc.articles.liked.sorted(:newest).to_a
    assert_equal [ articles(:archived) ], @marc.articles.archived.to_a
    assert_equal [ articles(:stevenson) ], @marc.articles.in_folder(folders(:startups)).to_a
    assert_equal [ articles(:stevenson), articles(:emerson) ], @marc.articles.tagged("LongReads").sorted(:newest).to_a
  end

  test "full-text search over title and text, with snippets" do
    results = @marc.articles.search("eminent painter")
    assert_equal [ articles(:emerson) ], results.to_a
    assert_equal 1, results.count
    snippet = results.with_search_snippets("eminent painter").first.search_snippet
    assert_includes snippet, "<mark>eminent</mark>"

    assert_equal [ articles(:stevenson) ], @marc.articles.search("Idlers").to_a
    assert_empty @marc.articles.search("secret").to_a
    assert_empty Article.search("")
  end

  test "progress updates clamp and never rewind to an older update" do
    article = articles(:emerson)
    article.update_progress(fraction: 1.4, position: 900)
    assert_equal 1.0, article.progress_fraction
    assert_equal 900, article.progress_position
    assert article.finished?

    article.update_progress(fraction: 0.1, position: 10, at: 2.days.ago)
    assert_equal 1.0, article.reload.progress_fraction
  end

  test "set_content stores the digest, the text and the word count" do
    article = articles(:pending)
    article.set_content("<p>Hello <em>there</em></p><p>world</p>")
    assert_equal "Hello there world", article.content_text
    assert_equal 3, article.word_count
    assert_equal Digest::SHA256.hexdigest("<p>Hello <em>there</em></p><p>world</p>"), article.content_version
  end

  test "original html round-trips through gzip" do
    article = articles(:pending)
    article.original_html = "<html>héllo</html>"
    article.save!
    assert_equal "<html>héllo</html>", article.reload.original_html
  end

  test "content_html_for makes archived image paths absolute" do
    article = Article.new(content_html: '<p><img src="/rails/active_storage/blobs/proxy/abc/x.png"></p>')
    assert_equal '<p><img src="https://texthyper.test/rails/active_storage/blobs/proxy/abc/x.png"></p>', article.content_html_for("https://texthyper.test/")
  end

  test "destroying leaves tombstones for the article and its highlights" do
    article = articles(:emerson)
    assert_difference "Deletion.count", 3 do
      article.destroy
    end
    assert_equal "Article", Deletion.last.record_type
    assert_equal article.id, Deletion.last.record_id
  end

  test "thumbnail for a lead image libvips can read" do
    article = articles(:emerson)
    article.lead_image.attach(io: StringIO.new(ArticleTestHelper::PIXEL_GIF), filename: "lead.gif", content_type: "image/gif")
    article.lead_image.analyze

    assert_not_nil article.thumbnail
  end

  test "no thumbnail when the lead image is not a readable image" do
    article = articles(:emerson)
    article.lead_image.attach(io: StringIO.new(""), filename: "preview.png", content_type: "image/png")
    article.lead_image.analyze

    assert_nil article.thumbnail
  end
end
