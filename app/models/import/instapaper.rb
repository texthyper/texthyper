# Instapaper, in two shapes.
#
# The CSV from Settings → Export: URL,Title,Selection,Folder,Timestamp,Tags.
# Folder is Unread, Archive, Starred or a folder name. Selection is the
# article's description or the text selected when saving, not a highlight
# (the CSV has no highlights). Tags is a JSON array. Some rows have
# Timestamp 0; they go to the oldest date in the file rather than to the top
# of the list.
#
# The GDPR export, sent on request: a zip with bookmarks.csv, highlights.csv
# and permanent_archive/<id>-<slug>.json, the page as Instapaper stored it.
# Its CSV values are Python bytes literals (b'Caf\xc3\xa9'), and its last
# columns are shifted: Folder holds the reading progress and Read Progress
# its time, so which folder an article was in is lost. Highlights point at
# an article ID that only the archive files tie to a URL; the rest are
# matched to articles by title.
class Import::Instapaper < Import::Parser
  FILES = %r{\.csv\z|(\A|/)permanent_archive/[^/]+\.json\z}i
  MIN_ARCHIVED_WORDS = 50

  def entries
    bookmarks, highlights, archive = [], [], {}
    each_file(FILES) do |name, text|
      if name.match?(/\.json\z/i)
        archive[File.basename(name)[/\A\d+/]] = JSON.parse(text).slice("url", "body", "words")
      else
        rows = csv_rows(text)
        if rows.first&.key?("article id") then highlights.concat(rows)
        elsif rows.first&.key?("url") then bookmarks.concat(rows)
        end
      end
    rescue JSON::ParserError
      next
    end

    entries = bookmarks.first&.key?("saved time") ? gdpr_entries(bookmarks, highlights, archive) : csv_entries(bookmarks)
    oldest = entries.filter_map(&:saved_at).min
    entries.each { |entry| entry.saved_at ||= oldest if entry.url }
  end

  private
    def csv_entries(rows)
      rows.filter_map do |row|
        url = pick(row, :url)
        next unless http_url?(url)
        folder = pick(row, :folder).to_s
        timestamp = pick(row, :timestamp)
        Import::Entry.new(
          url: url,
          title: pick(row, :title),
          excerpt: pick(row, :selection),
          saved_at: (parse_time(timestamp) unless timestamp.to_i.zero?),
          tags: tags_in(pick(row, :tags)),
          archived: folder.casecmp?("archive"),
          liked: folder.casecmp?("starred"),
          folder: (folder if folder.present? && !%w[unread archive starred].include?(folder.downcase))
        )
      end
    end

    def gdpr_entries(bookmarks, highlights, archive)
      stored_pages = archive.values.index_by { |page| Article.normalize_url(page["url"]) }
      entries = bookmarks.map { |row| decoded(row) }.filter_map do |row|
        url = pick(row, :url)
        next unless http_url?(url)
        page = stored_pages[Article.normalize_url(url)]
        Import::Entry.new(
          url: url,
          title: pick(row, :title),
          author: pick(row, :author),
          excerpt: pick(row, :description, :selection),
          saved_at: parse_time(pick(row, :"saved time")),
          published_at: parse_time(pick(row, :"published time")),
          archived: truthy?(pick(row, :archived)),
          liked: truthy?(pick(row, :liked)),
          progress: progress_in(row),
          content_html: (page["body"] if page && page["words"].to_i >= MIN_ARCHIVED_WORDS)
        )
      end

      by_url = entries.index_by { |entry| Article.normalize_url(entry.url) }
      by_title = {}
      highlights.map { |row| decoded(row) }.each do |row|
        next if truthy?(pick(row, :deleted))
        url = archive.dig(pick(row, :"article id"), "url")
        entry = by_url[Article.normalize_url(url)] if url
        entry ||= by_title[pick(row, :"article name")] ||= Import::Entry.new(title: pick(row, :"article name")).tap { |orphan| entries << orphan }
        entry.highlights << Import::Entry::Highlight.new(text: pick(row, :highlight), note: pick(row, :note), created_at: parse_time(pick(row, :time)))
      end
      entries
    end

    def decoded(row)
      row.transform_values { |value| unbyte(value) }
    end

    # b'It\xe2\x80\x99s' → It’s. Values that aren't bytes literals pass through.
    def unbyte(value)
      match = value.to_s.match(/\Ab(['"])(.*)\1\z/m) or return value
      match[2].b.gsub(/\\x(\h{2})|\\(.)/m) { $1 ? $1.hex.chr : { "n" => "\n", "r" => "\r", "t" => "\t" }.fetch($2, $2) }
        .force_encoding(Encoding::UTF_8).scrub
    end

    def progress_in(row)
      [ pick(row, :"read progress"), pick(row, :folder) ].find { |value| value.to_s.match?(/\A(0(\.\d+)?|1(\.0+)?)\z/) }&.to_f
    end

    def tags_in(value)
      Array(JSON.parse(value.to_s)).map { |tag| tag.is_a?(Hash) ? tag["name"] : tag }.map(&:to_s).compact_blank
    rescue JSON::ParserError
      split_tags(value)
    end
end
