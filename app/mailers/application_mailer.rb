class ApplicationMailer < ActionMailer::Base
  include SesConfigurable

  default from: "Texthyper <hello@texthyper.com>"
  layout "mailer"

  ses_configuration_set "texthyper-transactional"

  after_action :suppress_if_bounced

  private

  # Addresses that hard-bounced or complained before (Suppression, fed by
  # the SES webhook) are not written to again. It keeps the sender
  # reputation intact when someone feeds the login form a dead address
  # over and over.
  def suppress_if_bounced
    suppressed = Array(message.to).select { |email| Suppression.suppressed?(email) }
    return if suppressed.empty?

    mail.perform_deliveries = false
    Rails.logger.warn("Suppressed #{mailer_name}##{action_name} to #{suppressed.join(", ")} (previously bounced or complained)")
  end
end
