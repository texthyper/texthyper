require "test_helper"

class Api::V1::PromptEventsControllerTest < ActionDispatch::IntegrationTest
  include ApiTestHelper

  test "counts what a prompt did, with the token's platform and the app's version" do
    assert_difference -> { users(:marc).prompt_events.count } do
      api_post api_v1_prompt_events_path, { prompt: "review", name: "rated", app_version: "1.3.2" }
    end
    assert_response :created

    event = PromptEvent.last
    assert_equal [ "review", "rated", "ios", "1.3.2" ], [ event.prompt, event.name, event.platform, event.app_version ]
  end

  test "counts a tap that asked for the system's rating card apart from one that opened the store" do
    api_post api_v1_prompt_events_path, { prompt: "review", name: "requested", app_version: "1.3.2" }
    assert_response :created
    assert_equal "requested", PromptEvent.last.name
  end

  test "rejects a prompt or name we don't count" do
    body = api_post api_v1_prompt_events_path, { prompt: "rating", name: "shown" }
    assert_response :unprocessable_entity
    assert_equal [ "Prompt is not included in the list" ], body["errors"]
  end
end
