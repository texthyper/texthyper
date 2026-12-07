class Api::V1::SearchesController < Api::V1::BaseController
  def show
    query = params[:q].to_s.strip
    offset = params[:cursor].to_i
    articles = current_user.articles.search(query).with_search_snippets(query).with_list_includes.offset(offset).limit(limit + 1).to_a
    more = articles.size > limit
    articles = articles.first(limit)

    render json: {
      articles: articles.map { |article| article.as_json(host: host).merge(snippet: article.search_snippet) },
      next_cursor: more ? (offset + limit).to_s : nil
    }
  end
end
