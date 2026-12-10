# Matter's data export (Settings > Export, a zip it emails): a
# _matter_history.csv with one row per saved article (Title, Author, URL,
# Tags split by ";", In Queue, Favorited, Read, Last Interaction Date,
# File Id), the article text as content_<id>.html named by File Id, and a
# _matter_highlights.csv (Text, Highlighted Date, Note, Title) matched to
# articles by title. _matter_subscriptions.csv lists newsletters and is
# not read. Articles that left the queue are archived, as in Matter.
#
# Its Obsidian integration writes one Markdown file per article instead:
# a title heading, a "## Metadata" list (URL, Author, Published Date, tags
# as #tags) and a "## Highlights" list, with notes indented under the
# highlight they belong to. Upload that folder as a zip or a single .md.
class Import::Matter < Import::Parser
  HISTORY = /(\A|\/)_matter_history\.csv\z/i
  HIGHLIGHTS = /(\A|\/)_matter_highlights\.csv\z/i

  def entries
    history, highlights, contents, markdown = nil, nil, {}, []
    each_file do |name, text|
      case name
      when HISTORY then history = text
      when HIGHLIGHTS then highlights = text
      when /\.html?\z/i then contents[File.basename(name)] = text
      when /\.(md|markdown|txt)\z/i
        entry = parse_markdown(text, File.basename(name, ".*"))
        markdown << entry if entry
      end
    end
    entries = history ? export_entries(history, highlights, contents) : markdown
    raise Import::Error, "No _matter_history.csv or Markdown files with a URL were found." if entries.empty?
    entries
  end

  private
    def export_entries(history, highlights, contents)
      highlights_by_title = csv_rows(highlights.to_s).group_by { |row| unescape(row["title"]) }
      csv_rows(history).filter_map do |row|
        url = row["url"].to_s.strip
        next unless http_url?(url)
        title = unescape(row["title"])
        Import::Entry.new(
          url: url,
          title: title,
          author: unescape(row["author"]),
          saved_at: parse_time(row["last interaction date"]),
          tags: split_tags(row["tags"], ";"),
          archived: !truthy?(row["in queue"]),
          liked: truthy?(row["favorited"]),
          progress: (1.0 if truthy?(row["read"])),
          content_html: article_html(contents[row["file id"].to_s]),
          highlights: Array(highlights_by_title[title]).map { |highlight| export_highlight(highlight) }
        )
      end
    end

    # The page wraps the text in a container after an h1 title and an h4
    # byline, which the article already has.
    def article_html(page)
      return nil if page.blank?
      container = Nokogiri::HTML5(page).at_css("body .container") or return nil
      container.at_css("> h1")&.remove
      container.at_css("> h4")&.remove
      container.inner_html.strip.presence
    end

    def export_highlight(row)
      Import::Entry::Highlight.new(text: row["text"], note: row["note"], created_at: parse_time(row["highlighted date"]))
    end

    # Titles and authors come HTML-escaped, some with tags (<em>).
    def unescape(value)
      Nokogiri::HTML5.fragment(value.to_s).text.squish.presence
    end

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
