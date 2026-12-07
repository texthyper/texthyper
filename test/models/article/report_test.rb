require "test_helper"

class Article::ReportTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper
  setup do
    @article = articles(:emerson)
  end

  test "snapshots the article's domain and content version and files itself later" do
    report = nil
    assert_enqueued_with(job: ArticleReportFilingJob) do
      report = @article.reports.create!(problem: "images", platform: "web")
    end
    assert_equal "standardebooks.org", report.domain
    assert_equal @article.content_version, report.content_version
  end

  test "something else needs a comment" do
    report = @article.reports.new(problem: "other", platform: "web")
    assert_not report.valid?
    assert_equal [ "Tell us what's wrong" ], report.errors.full_messages

    report.comment = "The footnotes are gone"
    assert report.valid?
  end

  test "rejects unknown problems and platforms" do
    assert_not @article.reports.new(problem: "boring", platform: "web").valid?
    assert_not @article.reports.new(problem: "images", platform: "fax").valid?
  end

  test "files a new issue in Triage when the domain has none" do
    report = @article.reports.create!(problem: "images", comment: "The charts are blank", platform: "ios", app_version: "1.4")
    triage = stub_linear("triageIssueState", { "team" => { "triageIssueState" => { "id" => "triage-id" } } })
    created = stub_linear("issueCreate", { "issueCreate" => { "success" => true, "issue" => { "id" => "issue-1", "url" => "https://linear.app/killbridge/issue/TXT-90" } } }) do |input|
      assert_equal "triage-id", input["stateId"]
      assert_equal [ Linear::REPORT_LABEL_ID ], input["labelIds"]
      assert_equal "Fix reported problems with articles from standardebooks.org", input["title"]
      assert_includes input["description"], "**Images are missing or broken** · iOS 1.4"
      assert_includes input["description"], "> The charts are blank"
      assert_includes input["description"], "(#{@article.url})"
    end

    with_linear { report.file }

    assert_requested triage
    assert_requested created
    assert_equal "issue-1", report.reload.linear_issue_id
    assert_equal "https://linear.app/killbridge/issue/TXT-90", report.linear_issue_url
  end

  test "comments on the domain's issue while it is open" do
    @article.reports.create!(problem: "images", platform: "web", linear_issue_id: "issue-1", linear_issue_url: "https://linear.app/killbridge/issue/TXT-90")
    report = @article.reports.create!(problem: "formatting", platform: "web")
    stub_linear("state { type }", { "issue" => { "state" => { "type" => "triage" } } })
    commented = stub_linear("commentCreate", { "commentCreate" => { "success" => true } }) do |input|
      assert_equal "issue-1", input["issueId"]
      assert_includes input["body"], "**Formatting looks wrong** · Web"
    end

    with_linear { report.file }

    assert_requested commented
    assert_equal "issue-1", report.reload.linear_issue_id
  end

  test "files a new issue once the domain's issue is closed" do
    @article.reports.create!(problem: "images", platform: "web", linear_issue_id: "issue-1", linear_issue_url: "https://linear.app/killbridge/issue/TXT-90")
    report = @article.reports.create!(problem: "images", platform: "web")
    stub_linear("state { type }", { "issue" => { "state" => { "type" => "completed" } } })
    stub_linear("triageIssueState", { "team" => { "triageIssueState" => { "id" => "triage-id" } } })
    stub_linear("issueCreate", { "issueCreate" => { "success" => true, "issue" => { "id" => "issue-2", "url" => "https://linear.app/killbridge/issue/TXT-91" } } })

    with_linear { report.file }

    assert_equal "issue-2", report.reload.linear_issue_id
  end

  test "files nothing without a Linear key" do
    report = @article.reports.create!(problem: "images", platform: "web")
    report.file
    assert_nil report.reload.linear_issue_id
  end

  test "resolving an issue extracts each reported article again, once" do
    first = @article.reports.create!(problem: "images", platform: "web", linear_issue_url: "https://linear.app/killbridge/issue/TXT-9/fix-images")
    second = @article.reports.create!(problem: "formatting", platform: "web", linear_issue_url: "https://linear.app/killbridge/issue/TXT-9/fix-images")
    other_issue = articles(:others_article).reports.create!(problem: "images", platform: "web", linear_issue_url: "https://linear.app/killbridge/issue/TXT-90")

    assert_enqueued_jobs 1, only: ArticleExtractionJob do
      assert_equal [ @article ], Article::Report.resolve("txt-9")
    end

    assert @article.reload.pending?
    assert [ first, second ].all? { it.reload.resolved_at }
    assert_nil other_issue.reload.resolved_at
    assert_equal [], Article::Report.resolve("TXT-9"), "resolved reports stay resolved"
  end

  test "resolving takes only a Linear identifier" do
    assert_raises(ArgumentError) { Article::Report.resolve("TXT-9|.*") }
  end

  test "thanks the reader once the article comes out changed, with one email per article" do
    @article.reports.create!(problem: "images", platform: "web", linear_issue_url: "https://linear.app/killbridge/issue/TXT-9")
    @article.reports.create!(problem: "formatting", platform: "ios", linear_issue_url: "https://linear.app/killbridge/issue/TXT-9")
    Article::Report.resolve("TXT-9")

    extract(@article) { it.set_content("<p>Whoso would be a man must be a nonconformist.</p>") }

    assert_enqueued_emails 1
    assert @article.reports.all?(&:thanked_at)
    assert_no_enqueued_emails { @article.reports.thank }
  end

  test "a fix that didn't take thanks no one and leaves the report to resolve again" do
    report = @article.reports.create!(problem: "images", platform: "web", linear_issue_url: "https://linear.app/killbridge/issue/TXT-9")
    Article::Report.resolve("TXT-9")
    assert_equal @article.content_digest, report.reload.resolved_content_digest

    extract(@article) { }

    assert_no_enqueued_emails
    assert_nil report.reload.resolved_at
    assert_equal [ @article ], Article::Report.resolve("TXT-9")

    extract(@article) { it.status = "failed" }

    assert_no_enqueued_emails
    assert_nil report.reload.resolved_at
  end

  test "new addresses for the same images are not a fix" do
    @article.update!(content_html: %(<p>Trust thyself.</p><img src="/rails/active_storage/blobs/proxy/old-signed-id/a.png">))
    @article.reports.create!(problem: "images", platform: "web", linear_issue_url: "https://linear.app/killbridge/issue/TXT-9")
    Article::Report.resolve("TXT-9")

    extract(@article) { it.set_content(%(<p>Trust thyself.</p><img src="/rails/active_storage/blobs/proxy/new-signed-id/a.png">)) }

    assert_no_enqueued_emails
  end

  test "a fix outside extraction thanks the readers right away" do
    @article.reports.create!(problem: "formatting", platform: "web", linear_issue_url: "https://linear.app/killbridge/issue/TXT-9")

    assert_no_enqueued_jobs only: ArticleExtractionJob do
      assert_enqueued_emails(1) { Article::Report.resolve("TXT-9", re_extract: false) }
    end
  end

  test "readers of unresolved reports aren't thanked by an ordinary retry" do
    @article.reports.create!(problem: "images", platform: "web")
    @article.retry_extraction

    extract(@article) { it.set_content("<p>Trust thyself.</p>") }

    assert_no_enqueued_emails
  end

  private
    # Runs the extraction job with the pipeline replaced by the block,
    # which changes the article as an extraction would.
    def extract(article)
      article.reload
      assert article.pending?
      extraction = Object.new
      extraction.define_singleton_method(:run) { article.status = "ready"; yield article; article.save! }
      Article::Extraction.stub(:new, extraction) { ArticleExtractionJob.perform_now(article) }
    end

    def with_linear(&)
      Linear.stub(:configured?, true, &)
    end

    def stub_linear(fragment, data)
      stub_request(:post, Linear::API_URL)
        .with { |request| JSON.parse(request.body)["query"].include?(fragment) && (!block_given? || yield(JSON.parse(request.body).dig("variables", "input")) || true) }
        .to_return(status: 200, body: { data: data }.to_json, headers: { "Content-Type" => "application/json" })
    end
end
