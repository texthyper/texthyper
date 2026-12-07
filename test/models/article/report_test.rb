require "test_helper"

class Article::ReportTest < ActiveSupport::TestCase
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

  private
    def with_linear(&)
      Linear.stub(:configured?, true, &)
    end

    def stub_linear(fragment, data)
      stub_request(:post, Linear::API_URL)
        .with { |request| JSON.parse(request.body)["query"].include?(fragment) && (!block_given? || yield(JSON.parse(request.body).dig("variables", "input")) || true) }
        .to_return(status: 200, body: { data: data }.to_json, headers: { "Content-Type" => "application/json" })
    end
end
