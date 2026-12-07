require "test_helper"

class HighlightsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:marc)
    @article = articles(:emerson)
    sign_in_as @user
  end

  test "index" do
    get article_highlights_path(@article), as: :json
    assert_response :success
    assert_equal 2, response.parsed_body.size
  end

  test "create from the reader" do
    assert_difference -> { @article.highlights.count } do
      post article_highlights_path(@article), params: {
        highlight: { quote: { exact: "original and not", prefix: "painter which were ", suffix: " conventional" }, position: { start: 74, end: 90 }, content_version: @article.content_version, color: "green" }
      }, as: :json
    end
    assert_response :created
    assert_equal "green", response.parsed_body["color"]
    assert_equal 3, @article.reload.highlights_count
  end

  test "create rejects an empty highlight" do
    post article_highlights_path(@article), params: { highlight: { color: "yellow" } }, as: :json
    assert_response :unprocessable_entity
  end

  test "update comment and color" do
    highlight = highlights(:sentiment)
    patch highlight_path(highlight), params: { highlight: { comment: "So true", color: "pink" } }, as: :json
    assert_response :success
    assert_equal "So true", highlight.reload.comment
    assert_equal "pink", highlight.color
  end

  test "destroy" do
    highlight = highlights(:sentiment)
    delete highlight_path(highlight), as: :json
    assert_response :no_content
    assert_nil Highlight.find_by(id: highlight.id)
    assert_equal 1, @article.reload.highlights_count
  end

  test "someone else's highlight is not found" do
    patch highlight_path(highlights(:others_highlight)), params: { highlight: { color: "pink" } }, as: :json
    assert_response :not_found
  end

  test "card renders a png in each size and theme" do
    highlight = highlights(:sentiment)
    get highlight_card_path(highlight, format: :png)
    assert_response :success
    assert_equal "image/png", response.media_type
    assert response.body.start_with?("\x89PNG".b)
    image = Vips::Image.new_from_buffer(response.body, "")
    assert_equal [ 1080, 1080 ], image.size

    get highlight_card_path(highlight, format: :png, size: "wide", theme: "ink", note: "0", download: "1")
    assert_response :success
    assert_equal [ 1200, 630 ], Vips::Image.new_from_buffer(response.body, "").size
    assert_match(/attachment/, response.headers["Content-Disposition"])

    get highlight_card_path(highlights(:others_highlight), format: :png)
    assert_response :not_found
  end
end
