# Multi-select: one action on several articles at once, or with
# list=failed on every article that couldn't be saved.
class Articles::BulkController < ApplicationController
  include FolderDestination

  ACTIONS = %w[archive unarchive like unlike move tag delete epub retry].freeze
  # Retries start this far apart, so a long list neither fills the queue
  # ahead of new saves nor bursts at the Wayback Machine.
  RETRY_GAP = 20.seconds

  def create
    articles = params[:list] == "failed" ? Current.user.articles.failed : Current.user.articles.where(id: Array(params[:ids]))
    action = params[:bulk_action].to_s
    head :bad_request and return unless ACTIONS.include?(action)

    if action == "epub"
      ordered = articles.where.not(content_html: nil).order(saved_at: :asc).limit(50).to_a
      head :unprocessable_entity and return if ordered.empty?
      send_epub(Epub.new(ordered)) and return
    end

    count = articles.count
    folder = destination_folder if action == "move"
    articles.find_each.with_index do |article, index|
      case action
      when "archive" then article.archive
      when "unarchive" then article.unarchive
      when "like" then article.like
      when "unlike" then article.unlike
      when "move" then article.update!(folder: folder)
      when "tag" then article.add_tag(params[:name])
      when "delete" then article.destroy
      when "retry" then article.retry_extraction(pace: :bulk, wait: index * RETRY_GAP)
      end
    end

    redirect_back fallback_location: root_path, notice: "#{helpers.pluralize(count, "article")} #{folder ? "moved to #{folder.name}" : past_tense(action)}.", status: :see_other
  end

  private
    def past_tense(action)
      { "archive" => "archived", "unarchive" => "moved to Home", "like" => "liked", "unlike" => "unliked", "move" => "moved", "tag" => "tagged", "delete" => "deleted", "retry" => "queued to try again" }[action]
    end
end
