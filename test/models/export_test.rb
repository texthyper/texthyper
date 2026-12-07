require "test_helper"

class ExportTest < ActiveSupport::TestCase
  setup do
    @user = users(:marc)
    @article = articles(:emerson)
    @article.images.attach(io: StringIO.new(ArticleTestHelper::PIXEL_GIF), filename: "figure.gif", content_type: "image/gif")
    blob = @article.images.first.blob
    @article.update_columns(content_html: @article.content_html + %(<figure><img src="#{Rails.application.routes.url_helpers.rails_service_blob_proxy_path(blob.signed_id, blob.filename)}" alt=""></figure>))
  end

  def build(with_images: true)
    export = @user.exports.create!(with_images: with_images)
    perform_enqueued_jobs(only: ExportJob) { export.build_later }
    export.reload
  end

  def entries_of(export)
    names = {}
    export.file.open { |file| Zip::File.open(file.path) { |zip| zip.each { |entry| names[entry.name] = entry.get_input_stream.read } } }
    names
  end

  test "builds a zip with every format" do
    export = build
    assert export.done?, export.error_message
    assert_equal 5, export.articles_count
    assert_equal 2, export.highlights_count
    files = entries_of(export)

    csv = CSV.parse(files["articles.csv"], headers: true)
    assert_equal 5, csv.size
    row = csv.find { |r| r["url"] == @article.url }
    assert_equal "unread", row["status"]
    assert_equal "archive", csv.find { |r| r["url"] == articles(:archived).url }["status"]

    json = JSON.parse(files["articles.json"])
    article = json["articles"].find { |a| a["url"] == @article.url }
    assert_equal 2, article["highlights"].size
    assert_equal({ "start" => 186, "end" => 263 }, article["highlights"].find { |h| h["comment"] }["position"])
    assert_equal "Startups", json["articles"].find { |a| a["url"] == articles(:stevenson).url }["folder"]

    highlights = CSV.parse(files["highlights.csv"], headers: true)
    assert_equal %w[Highlight Title Author URL Note Location Date], highlights.headers
    assert_equal 2, highlights.size

    assert_includes files["highlights.md"], "> The sentiment they instil is of more value than any thought they may contain."
    assert_includes files["highlights.md"], "    The whole chapter in one line."
    assert_includes files["bookmarks.html"], %(<DT><H3>Startups</H3>)
    assert_includes files["bookmarks.html"], %(TAGS=")

    html_name = files.keys.find { |name| name.start_with?("articles/#{@article.id}-") }
    assert html_name, "article HTML missing"
    assert_includes files[html_name], "<h1>Self-Reliance"
    assert_match %r{src="\.\./images/[^"]+figure\.gif"}, files[html_name]
    assert_equal 1, files.keys.count { |name| name.start_with?("images/") }
  end

  test "without images the article HTML points at the server" do
    export = build(with_images: false)
    files = entries_of(export)
    html_name = files.keys.find { |name| name.start_with?("articles/#{@article.id}-") }
    assert_match %r{src="https?://[^/]+/rails/active_storage/}, files[html_name]
    assert_empty files.keys.grep(%r{\Aimages/})
  end

  test "the export imports back into an empty account" do
    export = build
    files = entries_of(export)
    other = users(:other)
    import = other.imports.create!(source: "texthyper", filename: "articles.json", file: { io: StringIO.new(files["articles.json"]), filename: "articles.json" })
    perform_enqueued_jobs(only: ImportJob) { import.run_later }
    import.reload
    assert import.done?, import.error_message
    assert_equal 5, import.articles_count
    assert_equal 2, import.highlights_count
    copy = other.articles.find_by!(url: @article.url)
    assert_equal({ "start" => 186, "end" => 263 }, copy.highlights.find_by("comment IS NOT NULL").position)
  end
end
