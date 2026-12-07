require "test_helper"

class WaybackRecoveryJobTest < ActiveJob::TestCase
  setup do
    @user = users(:other)
    @newest = failed_article("https://example.com/newest", 1.day.ago, "The page was not found (404)")
    @pdf = failed_article("https://example.com/file.pdf", 2.days.ago, "Not a web page (application/pdf)")
    @tried = failed_article("https://example.com/tried", 3.days.ago, "The page was not found (404), and the Wayback Machine has no copy")
    @oldest = failed_article("https://example.com/oldest", 4.days.ago, "The site answered 403")
    stub_request(:get, %r{\Ahttps://web\.archive\.org/web/\d{14}im_/}).to_return(status: 200, body: PIXEL_GIF, headers: { "Content-Type" => "image/gif" })
  end

  test "recovers the newest article from the Wayback Machine without fetching it live, then schedules the next" do
    stub_page(%r{\Ahttps://web\.archive\.org/web/\d{14}id_/https://example\.com/newest\z})

    Article::Extractor.stub(:call, extractor_result) do
      assert_enqueued_with(job: WaybackRecoveryJob, args: [ @user, [ @newest.saved_at, @newest.id ] ]) do
        WaybackRecoveryJob.perform_now(@user)
      end
    end

    assert_equal "ready", @newest.reload.status
    assert_equal "wayback", @newest.original_source
    assert_not_requested :get, "https://example.com/newest"
  end

  test "skips what the Wayback Machine can't help with and stops after the last article" do
    stub_request(:get, %r{\Ahttps://web\.archive\.org/web/\d{14}id_/https://example\.com/oldest\z}).to_return(status: 404)

    WaybackRecoveryJob.perform_now(@user, [ @newest.saved_at, @newest.id ])
    assert_equal "The site answered 403, and the Wayback Machine has no copy", @oldest.reload.error_message
    assert_not_requested :get, %r{file\.pdf|tried}

    assert_no_enqueued_jobs(only: WaybackRecoveryJob) do
      WaybackRecoveryJob.perform_now(@user, [ @oldest.saved_at, @oldest.id ])
    end
  end

  test "waits out a busy Wayback Machine and tries the same article again" do
    stub_request(:get, %r{\Ahttps://web\.archive\.org/}).to_return(status: 429)

    assert_enqueued_with(job: WaybackRecoveryJob, args: [ @user, nil ]) do
      WaybackRecoveryJob.perform_now(@user)
    end
    assert_equal "failed", @newest.reload.status
    assert_equal "The page was not found (404)", @newest.error_message
  end

  test "stops at a refused connection, leaving the article as it was" do
    stub_request(:get, %r{\Ahttps://web\.archive\.org/}).to_raise(Errno::ECONNREFUSED)

    assert_no_enqueued_jobs(only: WaybackRecoveryJob) { WaybackRecoveryJob.perform_now(@user) }
    assert_equal "failed", @newest.reload.status
    assert_equal "The page was not found (404)", @newest.error_message
  end

  private
    def failed_article(url, saved_at, error_message)
      @user.articles.create!(url: url, saved_at: saved_at, status: "failed", error_message: error_message)
    end
end
