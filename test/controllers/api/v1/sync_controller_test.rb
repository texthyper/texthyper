require "test_helper"

class Api::V1::SyncControllerTest < ActionDispatch::IntegrationTest
  include ApiTestHelper

  test "first sync returns everything and a cursor" do
    body = api_get api_v1_sync_path
    assert_response :success
    assert_equal users(:marc).articles.count, body["articles"].size
    assert_equal 2, body["highlights"].size
    assert_equal 2, body["folders"].size
    assert_equal 2, body["tags"].size
    assert_empty body["deletions"]
    assert_not body["has_more"]
    assert_equal highlights(:original).revision, body["cursor"]
    assert_nil body["articles"].first["content_html"]
  end

  test "incremental sync returns only changes and tombstones" do
    cursor = api_get(api_v1_sync_path)["cursor"]

    articles(:stevenson).unlike
    highlights(:original).update!(comment: "Later") # bumps emerson too
    folders(:video).destroy
    articles(:archived).destroy

    body = api_get api_v1_sync_path, since: cursor
    assert_equal [ articles(:stevenson).id, articles(:emerson).id ].sort, body["articles"].map { |a| a["id"] }.sort
    assert_equal [ highlights(:original).id ], body["highlights"].map { |h| h["id"] }
    assert_empty body["folders"]
    deletions = body["deletions"].map { |d| [ d["record_type"], d["record_id"] ] }
    assert_includes deletions, [ "folder", folders(:video).id ]
    assert_includes deletions, [ "article", articles(:archived).id ]
    assert_operator body["cursor"], :>, cursor

    assert_equal [], api_get(api_v1_sync_path, since: body["cursor"])["articles"]
  end

  test "pages large changes in revision order" do
    cursor = api_get(api_v1_sync_path)["cursor"]
    5.times { |i| users(:marc).articles.create!(url: "https://example.com/#{i}", title: "Article #{i}") }

    first = api_get api_v1_sync_path, since: cursor, limit: 2
    assert_equal 2, first["articles"].size
    assert first["has_more"]
    second = api_get api_v1_sync_path, since: first["cursor"], limit: 2
    third = api_get api_v1_sync_path, since: second["cursor"], limit: 2
    assert_equal 5, first["articles"].size + second["articles"].size + third["articles"].size
    assert_not third["has_more"]
  end

  test "does not leak other users' changes" do
    body = api_get api_v1_sync_path, since: 0
    assert_not_includes body["articles"].map { |a| a["id"] }, articles(:others_article).id
    assert_not_includes body["highlights"].map { |h| h["id"] }, highlights(:others_highlight).id
  end
end
