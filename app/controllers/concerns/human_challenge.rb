# Second step of human verification on forms that run an invisible Turnstile
# widget. When the widget cannot pass silently the form posts without a
# token, verification fails, and the controller renders an interstitial with
# a managed widget that resubmits the original request (carried in hidden
# fields) once it has a token. After two failed rounds a manual Continue
# button breaks the loop.
#
# Controllers define #human_challenge returning { url:, method:,
# turnstile_action:, fields: } with an explicit allowlist of fields to replay.
module HumanChallenge
  private
    def human_verification_failed
      @challenge = human_challenge
      @challenge_retry_count = [ params[:retrying].to_s.to_i, 0 ].max + 1

      render "shared/human_challenge", status: :unprocessable_entity
    end
end
