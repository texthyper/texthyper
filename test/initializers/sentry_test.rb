require "test_helper"
require "minitest/mock"

class SentryInitializerTest < ActiveSupport::TestCase
  test "texthyper.com reports to our Sentry project" do
    assert_equal "4512585235103744", configuration(host: "texthyper.com").dsn.project_id
  end

  test "a copy on another host doesn't report to us" do
    assert_nil configuration(host: "reader.example").dsn
    assert_nil configuration(host: nil).dsn
  end

  test "a copy can report to a Sentry project of its own" do
    dsn = "https://key@sentry.example/42"

    assert_equal dsn, configuration(host: "reader.example", sentry_dsn: dsn).dsn.to_s
  end

  private
    def configuration(host:, sentry_dsn: nil)
      original = ENV.to_h.slice("HOST", "SENTRY_DSN")
      ENV["HOST"], ENV["SENTRY_DSN"] = host, sentry_dsn

      Sentry::Configuration.new.tap do |config|
        Sentry.stub(:init, ->(&block) { block.call(config) }) { load Rails.root.join("config/initializers/sentry.rb") }
      end
    ensure
      ENV["HOST"], ENV["SENTRY_DSN"] = original.values_at("HOST", "SENTRY_DSN")
    end
end
