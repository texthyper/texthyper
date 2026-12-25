# SES event notifications (bounce, complaint, delivery, …) arrive here over an
# SNS HTTPS subscription. Permanent bounces and complaints become
# Suppressions; everything else is acknowledged and left to Sessy, which is
# subscribed to the same topic and keeps the full history.
#
# SNS posts three message types: SubscriptionConfirmation (once, when the
# subscription is created; confirmed here by fetching its URL), Notification
# (the SES event) and UnsubscribeConfirmation.
class Webhooks::SesController < ApplicationController
  # One verifier for the process so its signing-certificate cache is reused.
  SNS_MESSAGE_VERIFIER = Aws::SNS::MessageVerifier.new

  # Any AWS account can have SNS sign a message, so only our own topic is
  # trusted. A copy of the app on another host names its topic in SES_TOPIC_ARN.
  TOPIC_ARN = ENV.fetch("SES_TOPIC_ARN", "arn:aws:sns:eu-west-1:331562260529:ses-texthyper-events")

  allow_unauthenticated_access
  skip_before_action :verify_authenticity_token
  before_action :verify_sns_signature

  def notify
    sns_message = JSON.parse(request.raw_post)
    unless sns_message["TopicArn"] == TOPIC_ARN
      Rails.logger.error("SNS message from another topic refused (SES_TOPIC_ARN names ours): #{sns_message["TopicArn"].inspect}")
      return head :forbidden
    end

    case sns_message["Type"]
    when "SubscriptionConfirmation"
      confirm_subscription(sns_message["SubscribeURL"])
      head :ok
    when "Notification"
      record_suppressions(JSON.parse(sns_message["Message"]))
      head :ok
    when "UnsubscribeConfirmation"
      head :ok
    else
      head :bad_request
    end
  rescue JSON::ParserError
    head :bad_request
  end

  private
    def verify_sns_signature
      return if Rails.env.local?
      return if SNS_MESSAGE_VERIFIER.authentic?(request.raw_post)

      Rails.logger.error("SNS signature verification failed")
      head :forbidden
    rescue StandardError => e
      # A certificate download failure is not a reason to trust the message.
      Rails.logger.error("SNS signature verification error: #{e.class}: #{e.message}")
      head :forbidden
    end

    def confirm_subscription(subscribe_url)
      Faraday.get(subscribe_url) if subscribe_url.to_s.start_with?("https://sns.")
    rescue Faraday::Error => e
      Rails.logger.error("SNS subscription confirmation failed: #{e.message}")
    end

    # https://docs.aws.amazon.com/ses/latest/dg/event-publishing-retrieving-sns-contents.html
    def record_suppressions(event)
      case event["eventType"]
      when "Bounce"
        return unless event.dig("bounce", "bounceType") == "Permanent"
        at = Time.zone.parse(event.dig("bounce", "timestamp").to_s) || Time.current
        Array(event.dig("bounce", "bouncedRecipients")).each do |recipient|
          Suppression.record(recipient["emailAddress"], reason: "hard_bounce", at:)
        end
      when "Complaint"
        at = Time.zone.parse(event.dig("complaint", "timestamp").to_s) || Time.current
        Array(event.dig("complaint", "complainedRecipients")).each do |recipient|
          Suppression.record(recipient["emailAddress"], reason: "spam_complaint", at:)
        end
      end
    end
end
