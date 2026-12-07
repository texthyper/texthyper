# wallabag's JSON export: an array of entries with url, title, content,
# tags (names), is_archived, is_starred, created_at and annotations
# (quote + text). The archived content comes along, so extraction has
# something to work with even when the page is gone.
class Import::Wallabag < Import::Parser
  def entries
    entries = []
    each_file(/\.json\z/i) do |_name, text|
      Array(JSON.parse(text)).each do |item|
        next unless item.is_a?(Hash) && http_url?(item["url"])
        entry = Import::Entry.new(
          url: item["url"],
          title: item["title"],
          author: Array(item["published_by"]).join(", ").presence,
          saved_at: parse_time(item["created_at"]),
          published_at: parse_time(item["published_at"]),
          tags: Array(item["tags"]).map { |tag| tag.is_a?(Hash) ? tag["label"] : tag.to_s },
          archived: truthy?(item["is_archived"]),
          liked: truthy?(item["is_starred"]),
          content_html: item["content"].presence
        )
        Array(item["annotations"]).each do |annotation|
          next unless annotation.is_a?(Hash) && annotation["quote"].present?
          entry.highlights << Import::Entry::Highlight.new(text: annotation["quote"], note: annotation["text"], created_at: parse_time(annotation["created_at"]))
        end
        entries << entry
      end
    end
    entries
  rescue JSON::ParserError => error
    raise Import::Error, "The JSON could not be read: #{error.message.truncate(100)}"
  end
end
