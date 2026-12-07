# Amazon SES sends the mail (config/environments/production.rb picks the
# :ses_v2 delivery method) and SNS signs the event notifications that come
# back to Webhooks::SesController. Credentials are set per service rather
# than through Aws.config.update, so another AWS-flavoured client (an S3 or
# R2 bucket, say) can carry its own later.
if Rails.application.credentials.dig(:aws_ses, :access_key_id)
  aws_credentials = Aws::Credentials.new(
    Rails.application.credentials.aws_ses[:access_key_id],
    Rails.application.credentials.aws_ses[:secret_access_key]
  )

  Aws.config[:sesv2] = { region: Rails.application.credentials.aws_ses[:region], credentials: aws_credentials }
  Aws.config[:sns] = { region: Rails.application.credentials.aws_ses[:region], credentials: aws_credentials }
end
