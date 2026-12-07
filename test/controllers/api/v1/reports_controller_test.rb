require "test_helper"

class Api::V1::ReportsControllerTest < ActionDispatch::IntegrationTest
  include ApiTestHelper

  test "reports a problem with the token's platform and the app's version" do
    article = articles(:emerson)
    assert_difference -> { article.reports.count } do
      api_post api_v1_article_reports_path(article), { problem: "images", comment: "Blank charts", app_version: "1.4" }
    end
    assert_response :created

    report = article.reports.last
    assert_equal [ "images", "Blank charts", "ios", "1.4" ], [ report.problem, report.comment, report.platform, report.app_version ]
  end

  test "answers with the errors" do
    body = api_post api_v1_article_reports_path(articles(:emerson)), { problem: "other" }
    assert_response :unprocessable_entity
    assert_equal [ "Tell us what's wrong" ], body["errors"]
  end

  test "only for your own articles" do
    api_post api_v1_article_reports_path(articles(:others_article)), { problem: "images" }
    assert_response :not_found
  end
end
