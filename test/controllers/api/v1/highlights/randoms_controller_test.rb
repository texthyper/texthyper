require "test_helper"

class Api::V1::Highlights::RandomsControllerTest < ActionDispatch::IntegrationTest
  include ApiTestHelper

  test "returns one of the user's highlights with its article" do
    body = api_get api_v1_highlights_random_path
    assert_response :success
    assert_includes users(:marc).highlights.ids, body["id"]
    assert_equal articles(:emerson).title, body.dig("article", "title")
    assert_nil body.dig("article", "content_html")
  end

  test "is not found without highlights" do
    users(:marc).highlights.destroy_all
    api_get api_v1_highlights_random_path
    assert_response :not_found
  end
end
