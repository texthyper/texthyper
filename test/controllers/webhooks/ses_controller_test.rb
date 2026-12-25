require "test_helper"

class Webhooks::SesControllerTest < ActionDispatch::IntegrationTest
  test "a permanent bounce and a complaint suppress the address" do
    notify(bounce_event("Permanent", "gone@example.com"))
    assert_response :ok
    assert Suppression.suppressed?("Gone@example.com")
    assert_equal "hard_bounce", Suppression.find_by(email: "gone@example.com").reason

    notify(complaint_event("angry@example.com"))
    assert_equal "spam_complaint", Suppression.find_by(email: "angry@example.com").reason
  end

  test "a transient bounce and a delivery change nothing" do
    notify(bounce_event("Transient", "full@example.com"))
    notify({ eventType: "Delivery", delivery: { recipients: [ "fine@example.com" ] } })
    assert_equal 0, Suppression.count
  end

  test "a subscription confirmation is fetched" do
    stub = stub_request(:get, "https://sns.eu-west-1.amazonaws.com/confirm?Token=abc")
    post webhooks_ses_notify_path, params: { Type: "SubscriptionConfirmation", TopicArn: Webhooks::SesController::TOPIC_ARN, SubscribeURL: "https://sns.eu-west-1.amazonaws.com/confirm?Token=abc" }.to_json, headers: { "Content-Type" => "text/plain" }
    assert_response :ok
    assert_requested stub
  end

  test "another account's topic can neither suppress an address nor subscribe" do
    other_topic = "arn:aws:sns:eu-west-1:123456789012:ses-texthyper-events"
    notify(bounce_event("Permanent", "victim@example.com"), topic: other_topic)
    assert_response :forbidden
    assert_not Suppression.suppressed?("victim@example.com")

    post webhooks_ses_notify_path, params: { Type: "SubscriptionConfirmation", TopicArn: other_topic, SubscribeURL: "https://sns.eu-west-1.amazonaws.com/confirm?Token=abc" }.to_json, headers: { "Content-Type" => "text/plain" }
    assert_response :forbidden
    assert_not_requested :get, /sns/
  end

  test "suppressed addresses get no mail" do
    Suppression.record("marc@example.com", reason: "hard_bounce")
    assert_no_emails { UserMailer.with(user: users(:marc)).login_code.deliver_now }
  end

  private
    def notify(event, topic: Webhooks::SesController::TOPIC_ARN)
      post webhooks_ses_notify_path, params: { Type: "Notification", TopicArn: topic, Message: event.to_json }.to_json, headers: { "Content-Type" => "text/plain" }
    end

    def bounce_event(type, email)
      { eventType: "Bounce", bounce: { bounceType: type, timestamp: Time.current.iso8601, bouncedRecipients: [ { emailAddress: email } ] } }
    end

    def complaint_event(email)
      { eventType: "Complaint", complaint: { timestamp: Time.current.iso8601, complainedRecipients: [ { emailAddress: email } ] } }
    end
end
