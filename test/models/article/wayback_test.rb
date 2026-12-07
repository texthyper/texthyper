require "test_helper"

class Article::WaybackTest < ActiveSupport::TestCase
  setup do
    @cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
  end

  teardown do
    Rails.cache = @cache
  end

  test "asks for the capture closest to the time, without the Wayback toolbar" do
    assert_equal "https://web.archive.org/web/20120304050607id_/https://example.com/a", Article::Wayback.page_url("https://example.com/a", at: Time.utc(2012, 3, 4, 5, 6, 7))
    assert_equal "https://web.archive.org/web/20120304050607im_/https://example.com/a.png", Article::Wayback.image_url("https://example.com/a.png", at: Time.utc(2012, 3, 4, 5, 6, 7))
  end

  test "says it's Texthyper rather than a browser" do
    stub = stub_page(%r{web\.archive\.org}).with(headers: { "User-Agent" => Article::Wayback::USER_AGENT })
    Article::Wayback.fetch_page("https://example.com/a", at: Time.current)
    assert_requested stub
  end

  test "spaces requests out" do
    stub_page(%r{web\.archive\.org})
    Article::Wayback.min_interval = 0.2
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    3.times { Article::Wayback.fetch_page("https://example.com/a", at: Time.current) }
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :>=, 0.4
  ensure
    Article::Wayback.min_interval = 0
  end

  test "a 429 pauses every request until the pause is over" do
    stub_request(:get, %r{web\.archive\.org/web/.*/https://example\.com/a}).to_return(status: 429)
    stub_page(%r{web\.archive\.org/web/.*/https://example\.com/b})

    assert_raises(Article::Wayback::Busy) { Article::Wayback.fetch_page("https://example.com/a", at: Time.current) }
    assert_raises(Article::Wayback::Busy) { Article::Wayback.fetch_page("https://example.com/b", at: Time.current) }
    assert_not_requested :get, %r{example\.com/b}

    travel Article::Wayback::PAUSE + 1.second
    assert Article::Wayback.fetch_page("https://example.com/b", at: Time.current).body.present?
  end

  test "a refused connection is the firewall: everyone stays away for an hour" do
    stub_request(:get, %r{web\.archive\.org}).to_raise(Errno::ECONNREFUSED)
    assert_raises(Article::Wayback::Blocked) { Article::Wayback.fetch_page("https://example.com/a", at: Time.current) }

    travel Article::Wayback::PAUSE + 1.minute
    assert_raises(Article::Wayback::Blocked) { Article::Wayback.fetch_page("https://example.com/b", at: Time.current) }
    assert_requested :get, %r{web\.archive\.org}, times: 1

    travel Article::Wayback::BLOCKED_PAUSE
    assert_raises(Article::Wayback::Blocked) { Article::Wayback.fetch_page("https://example.com/b", at: Time.current) }
    assert_requested :get, %r{web\.archive\.org}, times: 2
  end

  test "stays within the budget of requests a minute" do
    stub_page(%r{web\.archive\.org})
    travel_to Time.current.beginning_of_minute

    Article::Wayback::REQUESTS_PER_MINUTE.times { Article::Wayback.fetch_page("https://example.com/a", at: Time.current) }
    assert_raises(Article::Wayback::Busy) { Article::Wayback.fetch_page("https://example.com/a", at: Time.current) }

    travel 1.minute
    assert Article::Wayback.fetch_page("https://example.com/a", at: Time.current)
  end
end
