require "test_helper"

class Api::V1::ArticlesControllerTest < ActionDispatch::IntegrationTest
  include ApiTestHelper

  test "lists unread articles newest first, without content" do
    body = api_get api_v1_articles_path
    assert_response :success
    titles = body["articles"].map { |a| a["title"] }
    assert_includes titles, articles(:emerson).title
    assert_not_includes titles, articles(:archived).title
    assert_not_includes titles, articles(:others_article).title
    assert_equal body["articles"].map { |a| a["saved_at"] }.sort.reverse, body["articles"].map { |a| a["saved_at"] }
    article = body["articles"].find { |a| a["id"] == articles(:emerson).id }
    assert_nil article["content_html"]
    assert_equal 2, article["highlights_count"]
    assert_equal %w[longreads management], article["tags"].sort
    assert_equal 0.4, article.dig("progress", "fraction")
    assert_nil body["next_cursor"]
  end

  test "says why a failed save failed, in words for a reader" do
    by_id = api_get(api_v1_articles_path(state: "all"))["articles"].index_by { |article| article["id"] }
    assert_equal "Page no longer exists", by_id[articles(:failed).id]["failure_reason"]
    assert_nil by_id[articles(:emerson).id]["failure_reason"]
  end

  test "filters by state, folder and tag" do
    assert_equal [ articles(:archived).id ], api_get(api_v1_articles_path, state: "archived")["articles"].map { |a| a["id"] }
    assert_equal [ articles(:stevenson).id, articles(:archived).id ].sort, api_get(api_v1_articles_path, state: "liked")["articles"].map { |a| a["id"] }.sort
    assert_equal [ articles(:stevenson).id ], api_get(api_v1_articles_path, folder_id: folders(:startups).id)["articles"].map { |a| a["id"] }
    assert_equal [ articles(:emerson).id ], api_get(api_v1_articles_path, tag: "Management")["articles"].map { |a| a["id"] }
  end

  test "paginates with an opaque cursor" do
    first = api_get api_v1_articles_path, state: "all", limit: 2
    assert_equal 2, first["articles"].size
    assert_not_nil first["next_cursor"]

    ids = first["articles"].map { |a| a["id"] }
    cursor = first["next_cursor"]
    while cursor
      page = api_get api_v1_articles_path, state: "all", limit: 2, cursor: cursor
      ids += page["articles"].map { |a| a["id"] }
      cursor = page["next_cursor"]
    end
    assert_equal users(:marc).articles.order(saved_at: :desc).ids, ids

    api_get api_v1_articles_path, cursor: "garbage"
    assert_response :success
  end

  test "shows an article as epub" do
    get api_v1_article_path(articles(:emerson), format: :epub), headers: api_headers
    assert_response :success
    assert_equal "application/epub+zip", response.media_type
    assert response.body.start_with?("PK")
  end

  test "shows an article with content, version, progress and highlights" do
    body = api_get api_v1_article_path(articles(:emerson))
    assert_response :success
    assert_equal articles(:emerson).content_html, body["content_html"]
    assert_equal articles(:emerson).content_version, body["content_version"]
    assert_equal 120, body.dig("progress", "position")
    assert_equal 2, body["highlights"].size
    assert_equal "The sentiment they instil is of more value than any thought they may contain.", body["highlights"].find { |h| h["color"] == "yellow" }.dig("quote", "exact")
  end

  test "does not show another user's article" do
    api_get api_v1_article_path(articles(:others_article))
    assert_response :not_found
  end

  test "creates an article from a url and queues extraction" do
    assert_enqueued_with(job: ArticleExtractionJob) do
      body = api_post api_v1_articles_path, { url: "https://example.com/post?utm_source=x", tags: [ "new" ], folder_id: folders(:video).id }
      assert_response :created
      assert_equal "https://example.com/post", body["url"]
      assert_equal "pending", body["status"]
      assert_equal [ "new" ], body["tags"]
      assert_equal folders(:video).id, body["folder_id"]
    end
  end

  test "creating with client html stores it and can archive straight away" do
    body = api_post api_v1_articles_path, { url: "https://example.com/paywalled", html: "<html><body><p>Hello</p></body></html>", title: "Paywalled", archived: true }
    assert_response :created
    article = Article.find(body["id"])
    assert_equal "client", article.original_source
    assert_equal "Paywalled", article.title
    assert article.archived?
  end

  test "creating records what it was saved from, by token and User-Agent" do
    post api_v1_articles_path, params: { url: "https://example.com/from-app" }, as: :json,
      headers: api_headers.merge("User-Agent" => "Texthyper/12 CFNetwork/1568.100.1 Darwin/24.0.0")
    assert_equal "ios", Article.find(json["id"]).saved_via

    post api_v1_articles_path, params: { url: "https://example.com/from-safari" }, as: :json,
      headers: api_headers.merge("User-Agent" => "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.0 Mobile/15E148 Safari/604.1")
    assert_equal "safari_extension", Article.find(json["id"]).saved_via
  end

  test "saving a url twice returns the existing article" do
    assert_no_difference -> { Article.count } do
      body = api_post api_v1_articles_path, { url: articles(:emerson).url }
      assert_response :ok
      assert_equal articles(:emerson).id, body["id"]
    end
  end

  test "rejects a bad url" do
    api_post api_v1_articles_path, { url: "not a url" }
    assert_response :unprocessable_entity
    assert json["errors"].any?
    post api_v1_articles_path, params: {}, headers: api_headers, as: :json
    assert_response :bad_request
  end

  test "updates title, state, folder, tags and progress" do
    article = articles(:emerson)
    body = api_patch api_v1_article_path(article), {
      title: "Renamed", liked: true, archived: true, folder_id: folders(:video).id,
      tags: [ "management", "fresh" ], progress: { fraction: 0.75, position: 300 }
    }
    assert_response :success
    assert_equal "Renamed", body["title"]
    assert body["liked"]
    assert body["archived"]
    assert_equal folders(:video).id, body["folder_id"]
    assert_equal %w[fresh management], body["tags"].sort
    assert_equal 0.75, body.dig("progress", "fraction")
    assert_equal 300, body.dig("progress", "position")
    assert_operator body["revision"], :>, 100
  end

  test "stale progress does not rewind newer progress" do
    body = api_patch api_v1_article_path(articles(:emerson)), { progress: { fraction: 0.1, position: 5, updated_at: 3.days.ago.iso8601 } }
    assert_response :success
    assert_equal 0.4, body.dig("progress", "fraction")
  end

  test "clearing the folder and unliking" do
    body = api_patch api_v1_article_path(articles(:stevenson)), { folder_id: nil, liked: false }
    assert_response :success
    assert_nil body["folder_id"]
    assert_not body["liked"]
  end

  test "deleting leaves tombstones for the article and its highlights" do
    assert_difference -> { Deletion.count }, 3 do
      api_delete api_v1_article_path(articles(:emerson))
    end
    assert_response :no_content
    assert_nil Article.find_by(id: articles(:emerson).id)
  end
end
