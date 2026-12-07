# Matter has no bulk export of its own; its Obsidian integration writes one
# Markdown file per article, which is what people have. Each file has a
# title heading, a "## Metadata" list (URL, Author, Published Date, tags
# as #tags) and a "## Highlights" list, with notes indented under the
# highlight they belong to. Upload the folder as a zip or a single .md.
class Import::Matter < Import::Parser
  def entries
    entries = []
    each_file(/\.(md|markdown|txt)\z/i) do |name, text|
      entry = parse_markdown(text, File.basename(name, ".*"))
      entries << entry if entry
    end
    raise Import::Error, "No Markdown files with a URL were found." if entries.empty?
    entries
  end

  private
    def parse_markdown(text, fallback_title)
      url = text[/^\*?\s*-?\s*(?:URL|Source|Link):\s*(?:\[[^\]]*\]\()?(https?:\/\/[^\s)]+)/i, 1] || text[%r{\((https?://[^\s)]+)\)}, 1] || text[%r{(https?://\S+)}, 1]
      return nil unless http_url?(url)
      title = text[/\A\s*#\s+(.+)$/, 1] || text[/^title:\s*"?(.+?)"?\s*$/i, 1] || fallback_title
      author = text[/^[*-]\s*Author:\s*(?:\[\[)?(.+?)(?:\]\])?\s*$/i, 1]
      published = text[/^[*-]\s*Published(?: Date)?:\s*(.+?)\s*$/i, 1]
      tags = text.scan(/(?:^|\s)#([\w-]+)/).flatten.uniq - %w[Highlights Metadata]
      Import::Entry.new(
        url: url, title: title&.strip, author: author&.strip, published_at: parse_time(published),
        tags: tags, highlights: highlights_from(text)
      )
    end

    # The list under "## Highlights": top-level items are highlights, deeper
    # items notes; "^block-ids" Matter appends are dropped.
    def highlights_from(text)
      section = text.split(/^##\s+Highlights\s*$/i, 2)[1]
      return [] if section.blank?
      section = section.split(/^##\s+/, 2).first
      highlights = []
      section.each_line do |line|
        next if line.blank?
        if line.match?(/\A[*-]\s/)
          highlights << Import::Entry::Highlight.new(text: line.sub(/\A[*-]\s+/, "").sub(/\s*\^[\w-]+\s*\z/, ""))
        elsif line.match?(/\A\s+[*-]\s/) && highlights.any?
          note = line.strip.sub(/\A[*-]\s+/, "").sub(/\A(?:Note|Comment):\s*/i, "")
          last = highlights.last
          last.note = [ last.note, note ].compact.join("\n")
        end
      end
      highlights
    end
end
