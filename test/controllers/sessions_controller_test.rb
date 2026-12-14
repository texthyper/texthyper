require "test_helper"
require "verify_human/test_helpers"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  include HumanVerification::TestHelpers

  setup { @user = users(:marc) }

  test "login and signup show the one email form" do
    get login_path
    assert_response :success
    assert_select "title", /Log in or sign up/
    assert_select "aside mark", 1
    assert_select "input[name=email_address]"

    get signup_path
    assert_response :success
  end

  test "the logo leads to the homepage on the apex, not back to login" do
    get login_url(host: "app.localhost")
    assert_select "main a[href='http://localhost/'] .logo-word"
  end

  test "a known address gets a code and the code page" do
    assert_emails 1 do
      perform_enqueued_jobs { post login_path, params: { email_address: " Marc@Example.com " } }
    end
    assert_redirected_to new_login_code_path
    assert_equal "marc@example.com", session[:login_code_email]
    assert_nil cookies[:session_id].presence

    email = ActionMailer::Base.deliveries.last
    assert_match(/\A\d{6} is your Texthyper code\z/, email.subject)
    assert_equal [ "marc@example.com" ], email.to
    assert_includes email.html_part.body.to_s, "@texthyper.com ##{email.subject[/\d{6}/]}"
    assert_match %r{/login/link\?sid=}, email.html_part.body.to_s
  end

  test "a new address makes an account and gets the welcome email" do
    assert_difference "User.count" do
      assert_emails 1 do
        perform_enqueued_jobs { post login_path, params: { email_address: "new@example.com" } }
      end
    end
    assert_redirected_to new_login_code_path
    assert_includes ActionMailer::Base.deliveries.last.html_part.body.to_s, "Welcome to Texthyper"
  end

  test "a mistyped new address gets a suggestion before any account or email" do
    assert_no_difference "User.count" do
      assert_no_emails { post login_path, params: { email_address: "new@gmai.com" } }
    end
    assert_response :unprocessable_entity
    assert_select "#suggestion", /Did you mean/
    assert_select "#suggestion button[name=use_suggestion]", "new@gmail.com"
    assert_select "input[name=checked_email_address][value='new@gmai.com']"
  end

  test "taking the suggestion signs up with the corrected address" do
    assert_difference "User.count" do
      perform_enqueued_jobs { post login_path, params: { email_address: "new@gmai.com", checked_email_address: "new@gmai.com", use_suggestion: "1" } }
    end
    assert_redirected_to new_login_code_path
    assert_equal [ "new@gmail.com" ], ActionMailer::Base.deliveries.last.to
  end

  test "Continue after the suggestion keeps the address as typed" do
    assert_difference "User.count" do
      post login_path, params: { email_address: "new@gmai.com", checked_email_address: "new@gmai.com" }
    end
    assert_redirected_to new_login_code_path
    assert_equal "new@gmai.com", session[:login_code_email]
  end

  test "an incomplete address cannot be kept as typed" do
    assert_no_difference "User.count" do
      post login_path, params: { email_address: "new@gmail", checked_email_address: "new@gmail" }
    end
    assert_response :unprocessable_entity
    assert_select "#suggestion", /looks incomplete. Did you mean/
    assert_select "#suggestion", { text: /as typed/, count: 0 }
  end

  test "a known address is never second-guessed" do
    @user.update_columns email_address: "marc@gmai.com"
    post login_path, params: { email_address: "marc@gmai.com" }
    assert_redirected_to new_login_code_path
  end

  test "a new address is turned away when sign-ups are closed" do
    ENV["ALLOW_SIGNUPS"] = "false"
    assert_no_difference "User.count" do
      assert_no_emails { post login_path, params: { email_address: "new@example.com" } }
    end
    assert_response :unprocessable_entity
    assert_select "#alert", /closed/
  ensure
    ENV.delete("ALLOW_SIGNUPS")
  end

  test "an invalid address is sent back to the form" do
    post login_path, params: { email_address: "nope" }
    assert_response :unprocessable_entity
    assert_select "#alert", /Email address/
  end

  test "asking again flags the resend" do
    perform_enqueued_jobs do
      post login_path, params: { email_address: @user.email_address }
      post login_path, params: { email_address: @user.email_address }
    end
    assert flash[:code_resent]
  end

  test "the code page needs an address in the session" do
    get new_login_code_path
    assert_redirected_to login_path
  end

  test "the right code logs in" do
    post login_path, params: { email_address: @user.email_address }
    code = LoginCode.generate_for(@user)

    post login_code_path, params: { code: LoginCode.format_display(code) }
    assert_redirected_to root_path
    assert cookies[:session_id].present?
    assert_nil session[:login_code_email]
    assert_nil LoginCode.find_by(user: @user)
  end

  test "a wrong code stays on the page and counts" do
    post login_path, params: { email_address: @user.email_address }
    code = LoginCode.generate_for(@user)

    post login_code_path, params: { code: "000000" }
    assert_response :unprocessable_entity
    assert_select "#alert", /didn't work/
    assert_equal 1, LoginCode.find_by(user: @user).attempts

    post login_code_path, params: { code: code }
    assert_redirected_to root_path
  end

  test "a first login says welcome" do
    post login_path, params: { email_address: "new@example.com" }
    code = LoginCode.generate_for(User.find_by!(email_address: "new@example.com"))
    post login_code_path, params: { code: }
    assert_redirected_to root_path
    assert_equal LoginCodesController::WELCOME, flash[:notice]
  end

  test "the link confirms and then logs in" do
    sid = @user.generate_token_for(:sign_in)

    get login_link_path(sid:)
    assert_response :success
    assert_select "h1", "Logging you in…"
    assert_nil cookies[:session_id].presence

    patch login_link_path, params: { sid: }
    assert_redirected_to root_path
    assert cookies[:session_id].present?
  end

  test "a bad or stale link goes back to login" do
    get login_link_path(sid: "nope")
    assert_redirected_to login_path

    sid = @user.generate_token_for(:sign_in)
    travel 2.days
    patch login_link_path, params: { sid: }
    assert_redirected_to login_path
    assert_nil cookies[:session_id].presence
  end

  test "a link for another account offers to switch" do
    sign_in_as users(:other)
    get login_link_path(sid: @user.generate_token_for(:sign_in))
    assert_response :success
    assert_select "h1", "Switch account?"
  end

  test "with Turnstile on, a form without a token gets the interstitial" do
    with_human_verification_configured do
      post login_path, params: { email_address: @user.email_address }
      assert_response :unprocessable_entity
      assert_select "h1", "One quick check"
      assert_select "input[name=email_address][value=?]", @user.email_address
      assert_select "input[name=retrying][value=1]"

      stub_human_verification(success: true, action: "sign_in")
      post login_path, params: { email_address: @user.email_address, cf_turnstile_response: "token" }
      assert_redirected_to new_login_code_path
    end
  end

  test "destroy" do
    sign_in_as @user

    assert_difference -> { @user.sessions.count }, -1 do
      delete logout_path
    end
    assert_redirected_to login_path
    # The cookie is cleared for the whole domain (the test jar keeps its own
    # copy, so the session row going is what shows it here).
    assert_match(/session_id=;.*domain=/, response.headers["set-cookie"].to_s)

    get root_path
    assert_redirected_to login_path
  end
end
