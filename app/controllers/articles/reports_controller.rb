class Articles::ReportsController < ApplicationController
  include ArticleScoped

  rate_limit to: 10, within: 1.hour, by: -> { Current.user.id }, with: -> { rejected("Too many reports, try again later.") }

  def create
    report = @article.reports.new(params.expect(report: %i[ problem comment ]).merge(platform: "web"))
    if report.save
      respond_to do |format|
        format.html { redirect_back fallback_location: article_path(@article), notice: thanks, status: :see_other }
        format.turbo_stream { render turbo_stream: turbo_stream.append_all("body", partial: "shared/flash", locals: { notice: thanks }) }
      end
    else
      rejected(report.errors.full_messages.to_sentence)
    end
  end

  private
    def thanks
      "Thanks, we'll take a look."
    end

    def rejected(message)
      respond_to do |format|
        format.html { redirect_back fallback_location: article_path(@article), alert: message, status: :see_other }
        format.turbo_stream { render turbo_stream: turbo_stream.update("report_errors", message), status: :unprocessable_entity }
      end
    end
end
