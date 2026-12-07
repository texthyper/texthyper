require "test_helper"

class Api::V1::HighlightsControllerTest < ActionDispatch::IntegrationTest
  include ApiTestHelper

  test "lists an article's highlights" do
    body = api_get api_v1_article_highlights_path(articles(:emerson))
    assert_response :success
    assert_equal 2, body.size
    assert_equal %w[article_id color comment content_version created_at id position quote revision updated_at], body.first.keys.sort
  end

  test "creates a highlight with quote and position" do
    assert_difference -> { articles(:emerson).highlights.count } do
      body = api_post api_v1_article_highlights_path(articles(:emerson)), {
        quote: { exact: "eminent painter", prefix: "written by an ", suffix: " which were" },
        position: { start: 12, end: 30 },
        content_version: articles(:emerson).content_version,
        color: "blue", comment: "Key phrase"
      }
      assert_response :created
      assert_equal "eminent painter", body.dig("quote", "exact")
      assert_equal 30, body.dig("position", "end")
      assert_equal "blue", body["color"]
    end
    assert_equal 3, articles(:emerson).reload.highlights_count
  end

  test "rejects an empty highlight" do
    api_post api_v1_article_highlights_path(articles(:emerson)), { color: "yellow" }
    assert_response :unprocessable_entity
  end

  test "updates color and comment" do
    body = api_patch api_v1_highlight_path(highlights(:original)), { color: "pink", comment: "Hmm" }
    assert_response :success
    assert_equal "pink", body["color"]
    assert_equal "Hmm", body["comment"]
  end

  test "deletes and leaves a tombstone" do
    assert_difference -> { Deletion.where(record_type: "Highlight").count } do
      api_delete api_v1_highlight_path(highlights(:original))
    end
    assert_response :no_content
  end

  test "cannot touch another user's highlights" do
    api_get api_v1_article_highlights_path(articles(:others_article))
    assert_response :not_found
    api_patch api_v1_highlight_path(highlights(:others_highlight)), { color: "pink" }
    assert_response :not_found
  end
end
