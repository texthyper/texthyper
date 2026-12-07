# Everything that changed since a revision, oldest first, across articles,
# highlights, folders, tags and deletions. Revisions come from one database
# sequence, so one cursor orders all five and a page is never torn.
class Api::V1::SyncsController < Api::V1::BaseController
  TYPES = { articles: Article, highlights: Highlight, folders: Folder, tags: Tag, deletions: Deletion }.freeze

  def show
    since = params[:since].to_i
    page_size = limit(default: 200, max: 500)

    changed = TYPES.flat_map do |key, model|
      scope = key == :articles ? current_user.articles.with_list_includes : current_user.public_send(key)
      scope.changed_since(since).limit(page_size + 1).map { |record| [ key, record ] }
    end
    changed.sort_by! { |_key, record| record.revision }
    page = changed.first(page_size)

    body = TYPES.keys.index_with { [] }
    page.each do |key, record|
      body[key] << (key == :deletions ? deletion_json(record) : record.as_json(host: host))
    end
    body[:cursor] = page.empty? ? since : page.last.last.revision
    body[:has_more] = changed.size > page_size
    render json: body
  end

  private
    def deletion_json(deletion)
      { record_type: deletion.record_type.underscore, record_id: deletion.record_id, revision: deletion.revision, deleted_at: deletion.created_at }
    end
end
