# Full-text search over title, author and article text through the stored
# search_vector column (a weighted tsvector, GIN indexed).
module Article::Searchable
  extend ActiveSupport::Concern

  class_methods do
    # prefix: true treats the last word as a prefix, for search-as-you-type.
    def search(query, prefix: false)
      query = query.to_s.strip
      return none if query.blank?
      prefix ? prefix_search(query) : plain_search(query)
    end

    # Adds search_snippet, the matching passage with <mark>s, to each row.
    def with_search_snippets(query)
      tsquery = tsquery_for(query.to_s.strip)
      select("articles.*", "ts_headline('english', coalesce(articles.content_text, ''), #{tsquery}, 'MaxFragments=2, MaxWords=30, MinWords=12, StartSel=<mark>, StopSel=</mark>') AS search_snippet")
    end

    def plain_search(query)
      where("articles.search_vector @@ websearch_to_tsquery('english', ?)", query)
        .reorder(Arel.sql(sanitize_sql_array([ "ts_rank(articles.search_vector, websearch_to_tsquery('english', ?)) DESC", query ])), saved_at: :desc)
    end

    def prefix_search(query)
      terms = prefix_terms(query)
      return none if terms.blank?
      where("articles.search_vector @@ to_tsquery('english', ?)", terms)
        .reorder(Arel.sql(sanitize_sql_array([ "ts_rank(articles.search_vector, to_tsquery('english', ?)) DESC", terms ])), saved_at: :desc)
    end

    def tsquery_for(query)
      sanitize_sql_array([ "websearch_to_tsquery('english', ?)", query ])
    end

    # "great wo" → "great & wo:*"
    def prefix_terms(query)
      words = query.scan(/[[:alnum:]]+/)
      return "" if words.empty?
      words[-1] = "#{words.last}:*"
      words.join(" & ")
    end
  end
end
