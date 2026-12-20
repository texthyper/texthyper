class Api::V1::PromptEventsController < Api::V1::BaseController
  rate_limit to: 30, within: 1.hour, by: -> { current_user.id }, with: -> { render json: { error: "Too many events, try again later" }, status: :too_many_requests }

  def create
    event = current_user.prompt_events.new(params.permit(:prompt, :name, :app_version).merge(platform: Current.api_token.platform))
    event.save ? head(:created) : render_errors(event)
  end
end
