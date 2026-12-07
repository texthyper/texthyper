# Texthyper's own export (Export#build): articles.json inside the zip or on
# its own. Round-trips folders, tags, state, progress, and highlights with
# their positions, so they anchor without re-matching.
class Import::Texthyper < Import::Parser
  def entries
    entries = []
    each_file(/articles\.json\z|\.json\z/i) do |_name, text|
      data = JSON.parse(text)
      data = data["articles"] if data.is_a?(Hash)
      Array(data).each do |item|
        next unless item.is_a?(Hash) && http_url?(item["url"])
        entries << Import::Entry.new(
          url: item["url"],
          title: item["title"],
          author: item["author"],
          excerpt: item["excerpt"],
          saved_at: parse_time(item["saved_at"]),
          published_at: parse_time(item["published_at"]),
          tags: Array(item["tags"]).map(&:to_s),
          folder: item["folder"].presence,
          archived: item["archived"] == true,
          liked: item["liked"] == true,
          progress: item.dig("progress", "fraction"),
          highlights: Array(item["highlights"]).filter_map { |highlight| highlight_from(highlight) }
        )
      end
    end
    raise Import::Error, "No articles.json found." if entries.empty?
    entries
  rescue JSON::ParserError => error
    raise Import::Error, "The JSON could not be read: #{error.message.truncate(100)}"
  end

  private
    def highlight_from(highlight)
      return nil unless highlight.is_a?(Hash)
      quote = highlight["quote"].is_a?(Hash) ? highlight["quote"] : { "exact" => highlight["text"].to_s }
      return nil if quote["exact"].blank?
      Import::Entry::Highlight.new(
        text: quote["exact"], note: highlight["comment"] || highlight["note"], color: highlight["color"],
        created_at: parse_time(highlight["created_at"]), quote: quote, position: highlight["position"]
      )
    end
end
