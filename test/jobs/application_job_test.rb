require "test_helper"

class ApplicationJobTest < ActiveJob::TestCase
  test "a login email goes ahead of the app's own jobs" do
    users(:other).send_login_email
    articles(:pending).extract_later

    mail = enqueued_jobs.find { |job| job["job_class"] == "ActionMailer::MailDeliveryJob" }
    extraction = enqueued_jobs.find { |job| job["job_class"] == "ArticleExtractionJob" }
    assert_operator mail["priority"].to_i, :<, extraction["priority"]
  end
end
