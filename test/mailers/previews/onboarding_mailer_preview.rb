# Preview all emails at http://localhost:3000/rails/mailers/onboarding_mailer
class OnboardingMailerPreview < ActionMailer::Preview
  def note
    OnboardingMailer.with(user: User.first).note
  end

  def first_save
    OnboardingMailer.with(user: User.first).first_save
  end

  def reading_tips
    OnboardingMailer.with(user: User.first).reading_tips
  end

  def late_code
    OnboardingMailer.with(user: User.first).late_code
  end

  def review_ask
    OnboardingMailer.with(user: User.first, wrote: true).review_ask
  end
end
