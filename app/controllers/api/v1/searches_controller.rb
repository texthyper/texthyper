class Api::V1::SearchesController < Api::V1::BaseController
  def show
    query = params[:q].to_s.strip
    offset = params[:cursor].to_i
    # Searching while typing: only which articles match, so no snippets,
    # which cost a pass over each article's text.
    prefix = params[:prefix] == "true"
    scope = current_user.articles.search(query, prefix: prefix)
    scope = scope.with_search_snippets(query) unless prefix
    articles = scope.with_list_includes.offset(offset).limit(limit + 1).to_a
    more = articles.size > limit
    articles = articles.first(limit)

    render json: {
      articles: articles.map { |article| article.as_json(host: host).merge(snippet: (article.search_snippet unless prefix)) },
      next_cursor: more ? (offset + limit).to_s : nil
    }
  end
end
