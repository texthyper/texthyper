require "test_helper"

class Api::V1::SearchAndMeTest < ActionDispatch::IntegrationTest
  include ApiTestHelper

  test "search returns matching articles with snippets" do
    body = api_get api_v1_search_path, q: "sentiment"
    assert_response :success
    assert_equal [ articles(:emerson).id ], body["articles"].map { |a| a["id"] }
    assert_match(/<mark>sentiment<\/mark>/i, body["articles"].first["snippet"])
    assert_nil body["next_cursor"]
  end

  test "search as you type matches the start of the last word" do
    assert_empty api_get(api_v1_search_path, q: "sentim")["articles"]
    found = api_get(api_v1_search_path, q: "sentim", prefix: "true")["articles"]
    assert_equal [ articles(:emerson).id ], found.map { |a| a["id"] }
    assert_nil found.first["snippet"]
  end

  test "empty search" do
    assert_empty api_get(api_v1_search_path, q: "")["articles"]
  end

  test "me returns the account, preferences and counts" do
    body = api_get api_v1_me_path
    assert_response :success
    assert_equal "marc@example.com", body["email_address"]
    assert_equal "sepia", body.dig("preferences", "theme")
    assert_equal 4, body.dig("counts", "unread")
    assert_equal 1, body.dig("counts", "archived")
    assert_equal 2, body.dig("counts", "highlights")
    assert_equal "Marc's iPhone", body["device_name"]
  end

  test "me updates preferences" do
    body = api_patch api_v1_me_path, { preferences: { theme: "dark", font_size: 5 } }
    assert_response :success
    assert_equal "dark", body["theme"]
    assert_equal 5, body["font_size"]
    assert_equal "georgia", body["font"]
  end

  test "deleting the account needs the code emailed to the address" do
    user = users(:marc)
    assert_emails 1 do
      perform_enqueued_jobs { api_post api_v1_me_deletion_code_path }
    end
    assert_response :accepted
    code = ActionMailer::Base.deliveries.last.text_part.body.to_s[/#(\d{6})/, 1]

    delete api_v1_me_path, params: { code: "000000" }, headers: api_headers, as: :json
    assert_response :unprocessable_entity
    assert_equal "That code didn't work", json["error"]
    assert_no_enqueued_jobs only: DestroyUserJob

    perform_enqueued_jobs only: DestroyUserJob do
      delete api_v1_me_path, params: { code: code }, headers: api_headers, as: :json
    end
    assert_response :no_content
    assert_nil User.find_by(id: user.id)
    assert_empty Article.where(user_id: user.id)

    api_get api_v1_me_path
    assert_response :unauthorized
  end

  test "a deleted account is shut before the job destroys it" do
    user = users(:marc)
    user.destroy_later

    assert_empty user.api_tokens.reload
    assert_empty user.sessions.reload
    assert_nil User.find_by(email_address: "marc@example.com")
    assert_enqueued_with job: DestroyUserJob, args: [ user ]
  end
end
