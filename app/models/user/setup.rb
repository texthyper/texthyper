# The three things that make Texthyper stick, offered on Home until each is
# done or dismissed: a way to save from the browser, the library from another
# app, and the app for iPhone, iPad or Android. The app step is the
# sidebar's app promo (User::AppPromo): dismissing either dismisses both.
module User::Setup
  extend ActiveSupport::Concern

  SETUP_STEPS = %w[ extension import app ].freeze

  def pending_setup_steps
    SETUP_STEPS.select { |step| setup_step_pending?(step) }
  end

  def setup_step_done?(step)
    case step
    when "extension" then api_tokens.extension.exists?
    when "import" then imports.where(status: "done").exists?
    when "app" then native_app?
    end
  end

  def dismiss_setup_step(step)
    if step == "app"
      dismiss_app_promo
    else
      update!(dismissed_setup_steps: dismissed_setup_steps | [ step ])
    end
  end

  private
    def setup_step_pending?(step)
      if step == "app"
        app_promo?
      else
        !step.in?(dismissed_setup_steps) && !setup_step_done?(step)
      end
    end
end
