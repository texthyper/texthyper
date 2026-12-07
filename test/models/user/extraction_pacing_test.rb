require "test_helper"

class User::ExtractionPacingTest < ActiveSupport::TestCase
  setup do
    @user = users(:marc)
    freeze_time
  end

  test "a burst starts at once, then each extraction waits its turn" do
    assert_equal [ 0 ], reserve(:save, 120).uniq
    assert_equal [ 10, 20, 30 ], reserve(:save, 3)
  end

  test "bulk work doesn't hold up new saves" do
    reserve(:bulk, 150)
    assert_equal 153, reserve(:bulk, 1).first
    assert_equal 0, reserve(:save, 1).first
  end

  test "the burst comes back with time, and never grows past itself" do
    reserve(:save, 121)
    travel 1.minute
    assert_equal [ 0, 0, 0, 0, 0, 10 ], reserve(:save, 6)
    travel 1.week
    assert_equal [ 0 ], reserve(:save, 120).uniq
    assert_equal 10, reserve(:save, 1).first
  end

  test "accounts don't share a pace" do
    reserve(:save, 130)
    other = User.create!(email_address: "pacing@example.com")
    assert_equal 0, other.reserve_extraction(:save).to_i
  end

  test "an import past the burst spreads its extractions" do
    reserve(:bulk, 100)
    import = @user.imports.new(source: "urls", filename: "urls.txt")
    import.file.attach(io: StringIO.new("https://example.com/p1\nhttps://example.com/p2\n"), filename: "urls.txt")
    import.save!
    assert_enqueued_with(job: ArticleExtractionJob, at: 6.seconds.from_now) { import.run }
    assert import.done?, import.error_message
  end

  test "a retry waits at least the gap it was given" do
    assert_enqueued_with(job: ArticleExtractionJob, at: 40.seconds.from_now) do
      articles(:failed).retry_extraction(pace: :bulk, wait: 40.seconds)
    end
  end

  private
    def reserve(pace, times)
      Array.new(times) { @user.reserve_extraction(pace).to_i }
    end
end
