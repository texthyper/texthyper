require "test_helper"

class Articles::ReportsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @article = articles(:emerson)
    sign_in_as users(:marc)
  end

  test "reports a problem from the reader" do
    assert_difference -> { @article.reports.count } do
      post article_reports_path(@article), params: { report: { problem: "formatting", comment: "Code blocks lost their line breaks" } }, as: :turbo_stream
    end
    assert_response :success
    assert_match "Thanks, we&#39;ll take a look.", response.body

    report = @article.reports.last
    assert_equal "formatting", report.problem
    assert_equal "web", report.platform
  end

  test "shows why a report was turned away" do
    assert_no_difference -> { Article::Report.count } do
      post article_reports_path(@article), params: { report: { problem: "other" } }, as: :turbo_stream
    end
    assert_response :unprocessable_entity
    assert_match "Tell us what's wrong", response.body
  end

  test "only for your own articles" do
    post article_reports_path(articles(:others_article)), params: { report: { problem: "images" } }, as: :turbo_stream
    assert_response :not_found
  end

  test "the article menu offers it" do
    get article_path(@article)
    assert_select "button[data-action='article-actions#report'][data-article-actions-url-param=?]", article_reports_path(@article)
    assert_select "dialog#report_dialog input[type=radio][name='report[problem]']", count: Article::Report::PROBLEMS.size
  end
end
