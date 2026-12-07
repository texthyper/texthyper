# Omnivore's export zip: metadata_*.json files (arrays of items with slug,
# title, url, author, description, labels, state, readingProgress, savedAt,
# publishedAt), content/<slug>.html with the extracted article, and
# highlights/<slug>.md with one blockquote per highlight, a note on the
# lines after it.
class Import::Omnivore < Import::Parser
  def entries
    items, contents, notes = [], {}, {}
    each_file do |name, text|
      base = File.basename(name)
      case name
      when /metadata.*\.json\z/i then items.concat(Array(JSON.parse(text)))
      when %r{(\A|/)content/.+\.html?\z}i then contents[base.sub(/\.html?\z/i, "")] = text
      when %r{(\A|/)highlights/.+\.md\z}i then notes[base.sub(/\.md\z/i, "")] = text
      end
    end
    raise Import::Error, "No metadata_*.json files found. Upload the zip Omnivore exported." if items.empty? && contents.empty?

    items.filter_map do |item|
      next unless item.is_a?(Hash) && http_url?(item["url"])
      slug = item["slug"].to_s
      progress = item["readingProgress"].to_f
      progress /= 100 if progress > 1
      Import::Entry.new(
        url: item["url"],
        title: item["title"],
        author: item["author"],
        excerpt: item["description"],
        saved_at: parse_time(item["savedAt"]),
        published_at: parse_time(item["publishedAt"]),
        tags: Array(item["labels"]).map { |label| label.is_a?(Hash) ? label["name"] : label.to_s },
        archived: item["state"].to_s.casecmp?("archived"),
        progress: (progress if progress.positive?),
        content_html: contents[slug],
        highlights: highlights_from(notes[slug])
      )
    end
  rescue JSON::ParserError => error
    raise Import::Error, "A metadata file could not be read: #{error.message.truncate(100)}"
  end

  private
    def highlights_from(markdown)
      return [] if markdown.blank?
      highlights = []
      quote, note = [], []
      flush = lambda do
        highlights << Import::Entry::Highlight.new(text: quote.join(" "), note: note.join("\n").presence) if quote.any?
        quote, note = [], []
      end
      in_quote = false
      markdown.each_line do |line|
        line = line.rstrip
        if line.start_with?(">")
          flush.call if quote.any? && !in_quote
          quote << line.sub(/\A>\s?/, "")
          in_quote = true
        elsif line.blank?
          in_quote = false
        elsif quote.any?
          in_quote = false
          note << line
        end
      end
      flush.call
      highlights
    end
end
