class Api::V1::ReportsController < Api::V1::BaseController
  rate_limit to: 10, within: 1.hour, by: -> { current_user.id }, with: -> { render json: { error: "Too many reports, try again later" }, status: :too_many_requests }

  def create
    article = current_user.articles.find(params[:article_id])
    report = article.reports.new(params.permit(:problem, :comment, :app_version).merge(platform: Current.api_token.platform))
    report.save ? head(:created) : render_errors(report)
  end
end
