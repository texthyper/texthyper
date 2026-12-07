# GoodLinks' JSON export: an array of links with url, title, summary,
# author, tags, starred, addedAt and readAt (Unix seconds). A link that
# has been read is archived here.
class Import::Goodlinks < Import::Parser
  def entries
    entries = []
    each_file(/\.json\z/i) do |_name, text|
      links = JSON.parse(text)
      links = links["links"] || links["items"] || links.values.find { |value| value.is_a?(Array) } || [] if links.is_a?(Hash)
      Array(links).each do |link|
        next unless link.is_a?(Hash) && http_url?(link["url"])
        entries << Import::Entry.new(
          url: link["url"],
          title: link["title"],
          author: link["author"],
          excerpt: link["summary"],
          saved_at: parse_time(link["addedAt"]),
          tags: Array(link["tags"]).map(&:to_s),
          liked: link["starred"] == true,
          archived: link["readAt"].present?
        )
      end
    end
    entries
  rescue JSON::ParserError => error
    raise Import::Error, "The JSON could not be read: #{error.message.truncate(100)}"
  end
end
