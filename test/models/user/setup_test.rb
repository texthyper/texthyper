require "test_helper"

class User::SetupTest < ActiveSupport::TestCase
  setup { @user = users(:other) }

  test "a new account has all three steps ahead of it" do
    assert_equal %w[ extension import app ], User.create!(email_address: "new@example.com").pending_setup_steps
  end

  test "an extension token completes the extension step, an iOS token the app step" do
    @user.api_tokens.create!(device_name: "Firefox on Windows extension", platform: "extension")
    assert_equal %w[ import app ], @user.pending_setup_steps

    @user.api_tokens.create!(device_name: "iPad", platform: "ios")
    assert_equal %w[ import ], @user.pending_setup_steps
  end

  test "only a finished import completes the import step" do
    import = @user.imports.new(source: "auto", status: "running")
    import.save!(validate: false)
    assert_includes @user.pending_setup_steps, "import"

    import.update_column(:status, "done")
    assert_not_includes @user.pending_setup_steps, "import"
  end

  test "a dismissed step stays dismissed" do
    @user.dismiss_setup_step("import")
    @user.dismiss_setup_step("import")
    assert_equal %w[ import ], @user.reload.dismissed_setup_steps
    assert_equal %w[ extension app ], @user.pending_setup_steps
  end

  test "the app step and the sidebar's app promo are dismissed together" do
    @user.dismiss_setup_step("app")
    assert_not @user.reload.app_promo?
    assert_not_includes @user.pending_setup_steps, "app"

    other = User.create!(email_address: "new@example.com")
    other.dismiss_app_promo
    assert_not_includes other.pending_setup_steps, "app"
  end
end
