# The emails after signup (User::Onboarding), written as plain text from
# Marc, with replies going to his own inbox: texthyper.com receives no mail.
class OnboardingMailer < ApplicationMailer
  helper IphoneAppHelper, ReviewLinksHelper

  default from: "Marc Köhlbrugge <marc@texthyper.com>", reply_to: "hey@marckohlbrugge.com"

  before_action { @user = params[:user] }
  before_action :set_unsubscribe

  def note
    mail to: @user.email_address, subject: "Texthyper"
  end

  def first_save
    mail to: @user.email_address, subject: "Saving your first article"
  end

  def reading_tips
    mail to: @user.email_address, subject: "A few things for reading in Texthyper"
  end

  # A one-off (TXT-164) for launch signups who never got in because an
  # import held up their login code on December 11 and 12, 2026.
  def late_code
    mail to: @user.email_address, subject: "Your Texthyper login code"
  end

  # A one-off (TXT-181): Marc asks people who keep using Texthyper to rate
  # it, with a link for each store they got it from (User::ReviewAsk).
  def review_ask
    @wrote = params[:wrote]
    @stores = @user.review_stores
    mail to: @user.email_address, subject: "A small favor"
  end

  private
    # A link in the footer, and the one-click header mail apps show as
    # their own Unsubscribe button.
    def set_unsubscribe
      @unsubscribe_url = onboarding_unsubscription_url(token: @user.generate_token_for(:onboarding_unsubscribe), subdomain: "app")
      headers["List-Unsubscribe"] = "<#{@unsubscribe_url}>"
      headers["List-Unsubscribe-Post"] = "List-Unsubscribe=One-Click"
    end
end
