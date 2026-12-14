require "test_helper"

class Api::V1::TokensControllerTest < ActionDispatch::IntegrationTest
  include ApiTestHelper

  test "a login code is emailed and buys a token" do
    assert_emails 1 do
      perform_enqueued_jobs { post api_v1_login_codes_path, params: { email: "Marc@example.com" }, as: :json }
    end
    assert_response :accepted
    assert json["sent"]
    code = ActionMailer::Base.deliveries.last.subject[/\d{6}/]

    assert_difference -> { users(:marc).api_tokens.count } do
      post api_v1_tokens_path, params: { email: "marc@example.com", code: code, device_name: "Test iPad" }, as: :json
    end
    assert_response :created
    assert_match(/\Ath_/, json["token"])
    assert_equal "marc@example.com", json.dig("user", "email_address")

    get api_v1_me_path, headers: api_headers(json["token"])
    assert_response :success
    assert_equal "Test iPad", JSON.parse(response.body)["device_name"]
  end

  test "a new address gets an account when sign-ups are open, and nothing when closed" do
    assert_difference "User.count" do
      post api_v1_login_codes_path, params: { email: "new@example.com" }, as: :json
    end
    assert_response :accepted

    ENV["ALLOW_SIGNUPS"] = "false"
    assert_no_difference "User.count" do
      assert_no_enqueued_emails { post api_v1_login_codes_path, params: { email: "another@example.com" }, as: :json }
    end
    assert_response :accepted
  ensure
    ENV.delete("ALLOW_SIGNUPS")
  end

  test "the App Review account signs in with its fixed code and gets no email" do
    AppReview.stub(:email, "other@example.com") do
      AppReview.stub(:code, "424242") do
        assert_no_enqueued_emails { post api_v1_login_codes_path, params: { email: "other@example.com" }, as: :json }
        assert_response :accepted

        post api_v1_tokens_path, params: { email: "other@example.com", code: "000000", device_name: "Review" }, as: :json
        assert_response :unauthorized

        assert_difference -> { users(:other).api_tokens.count } do
          post api_v1_tokens_path, params: { email: "other@example.com", code: "424-242", device_name: "Review" }, as: :json
        end
        assert_response :created

        # Only that account; everyone else still needs the emailed code.
        post api_v1_tokens_path, params: { email: "marc@example.com", code: "424242", device_name: "x" }, as: :json
        assert_response :unauthorized
      end
    end
  end

  test "a token records the platform that signed in, guessing from the User-Agent without one" do
    post api_v1_tokens_path, params: { email: "marc@example.com", code: LoginCode.generate_for(users(:marc)), device_name: "Chrome on Mac extension", platform: "extension" }, as: :json
    assert_response :created
    assert ApiToken.authenticate(json["token"]).extension?

    post api_v1_tokens_path, params: { email: "marc@example.com", code: LoginCode.generate_for(users(:marc)), device_name: "iPhone" }, headers: { "User-Agent" => "Texthyper/12 CFNetwork/1568.100.1 Darwin/24.0.0" }, as: :json
    assert_response :created
    assert ApiToken.authenticate(json["token"]).ios?
  end

  test "rejects a wrong code" do
    LoginCode.generate_for(users(:marc))
    post api_v1_tokens_path, params: { email: "marc@example.com", code: "000000", device_name: "x" }, as: :json
    assert_response :unauthorized
    assert_equal "That code didn't work", json["error"]
  end

  test "revokes the current token" do
    assert_difference -> { ApiToken.count }, -1 do
      api_delete current_api_v1_tokens_path
    end
    assert_response :no_content

    get api_v1_me_path, headers: api_headers
    assert_response :unauthorized
  end

  test "requires a bearer token" do
    get api_v1_me_path
    assert_response :unauthorized
    get api_v1_me_path, headers: api_headers("bogus")
    assert_response :unauthorized
  end

  test "an address with no real ending gets no account and no code" do
    assert_no_difference "User.count" do
      assert_no_enqueued_emails { post api_v1_login_codes_path, params: { email: "new@gmail" }, as: :json }
    end
    assert_response :unprocessable_entity
    assert_includes response.parsed_body["errors"], "Email address looks incomplete. Check the part after the @"
  end
end
