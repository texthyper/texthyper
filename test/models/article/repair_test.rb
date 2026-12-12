require "test_helper"

class Article::RepairTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    @emerson, @stevenson, @failed = articles(:emerson, :stevenson, :failed)
    @marcs = Article.where(id: [ @emerson, @stevenson, @failed ])
  end

  test "extracts every article the scan caught again, once per fix" do
    assert_equal [ @emerson, @failed, @stevenson ].sort_by(&:id), Article::Repair.start("TXT-9", @marcs).sort_by(&:id)
    assert [ @emerson, @stevenson, @failed ].all? { it.reload.pending? }
    assert_equal "failed", @failed.repairs.sole.prior_status

    assert_equal [], Article::Repair.start("TXT-9", @marcs), "already caught for this fix"
  end

  test "refetch drops the page the server fetched, not one an app sent" do
    @emerson.update!(original_html: "<p>Paywall</p>", original_source: "fetched")
    @stevenson.update!(original_html: "<p>Rendered</p>", original_source: "client")

    Article::Repair.start("TXT-9", @marcs, refetch: true)

    assert_nil @emerson.reload.original_html
    assert_equal "<p>Rendered</p>", @stevenson.reload.original_html
  end

  test "leaves an article with an open report to the report" do
    @emerson.reports.create!(problem: "images", platform: "web")
    assert_not_includes Article::Repair.start("TXT-9", @marcs), @emerson
  end

  test "one email per user and fix, once every article is extracted, listing those that came out better" do
    Article::Repair.start("TXT-9", @marcs)
    Article::Repair.start("TXT-9", Article.where(id: articles(:others_article)))

    assert_no_enqueued_emails do
      extract(@emerson) { it.set_content("<p>Whoso would be a man must be a nonconformist.</p>") }
      extract(@failed) { it.set_content("<p>Found it.</p>") }
    end

    assert_enqueued_emails(1) do
      extract(@stevenson) { } # came out the same: not listed
    end
    assert_equal [ @emerson, @failed ].map(&:id).sort, Article::Repair.where(user: users(:marc)).where.not(notified_at: nil).pluck(:article_id).sort

    assert_no_enqueued_emails { Article::Repair.where(user: users(:marc)).first.notify_owner }
  end

  test "no email when nothing came out better" do
    Article::Repair.start("TXT-9", Article.where(id: @stevenson))
    assert_no_enqueued_emails { extract(@stevenson) { } }
    assert @stevenson.repairs.sole.settled_at
  end

  test "an extraction that gives up still settles the article" do
    Article::Repair.start("TXT-9", Article.where(id: @failed))
    job = ArticleExtractionJob.new(@failed.reload)
    job.exception_executions = { "[Article::Wayback::Busy]" => 9 }
    Article::Extraction.stub(:new, ->(*) { raise Article::Wayback::Busy, "Busy" }) { job.perform_now }

    assert @failed.reload.failed?
    assert @failed.repairs.sole.settled_at
  end

  private
    def extract(article)
      article.reload
      extraction = Object.new
      extraction.define_singleton_method(:run) { article.status = "ready"; yield article; article.save! }
      Article::Extraction.stub(:new, extraction) { ArticleExtractionJob.perform_now(article) }
    end
end
