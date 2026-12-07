ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "webmock/minitest"
require "minitest/mock"
require_relative "test_helpers/session_test_helper"

# No real HTTP in tests; localhost is for Capybara's app server.
WebMock.disable_net_connect!(allow_localhost: true)

# Every fetched host resolves to a public address unless a test says otherwise.
Article::Fetcher.resolver = ->(_host) { [ "93.184.215.14" ] }
Article::Wayback.min_interval = 0

ActionDispatch::IntegrationTest.include Skooma::Minitest[Rails.root.join("docs/openapi.yml"), path_prefix: "/api/v1"]

Dir[Rails.root.join("test/test_helpers/**/*.rb")].each { |file| require file }

module ActiveSupport
  class TestCase
    parallelize(workers: :number_of_processors)

    fixtures :all

    include ActiveJob::TestHelper
    include ArticleTestHelper

    # Fixtures carry revisions below 100; records made in a test come after.
    setup { ActiveRecord::Base.connection.execute("SELECT setval('revisions', 100, true)") }
  end
end
