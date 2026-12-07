# Readwise Reader's documents CSV (Title, URL, Document tags, Saved date,
# Reading progress, Location, Seen; Location is new/later/shortlist/
# archive/feed) and Readwise's highlights CSV (Highlight, Book Title, Book
# Author, Note, Color, Tags, Location, Highlighted at, ...), which has no
# URL, so its entries are matched to articles by title.
class Import::Readwise < Import::Parser
  def entries
    entries = []
    each_file(/\.csv\z/i) do |_name, text|
      rows = csv_rows(text)
      next if rows.empty?
      entries.concat(rows.first.key?("highlight") ? highlight_entries(rows) : document_entries(rows))
    end
    entries
  end

  private
    def document_entries(rows)
      rows.filter_map do |row|
        url = pick(row, :url, "source url")
        next unless http_url?(url)
        location = pick(row, :location).to_s.downcase
        progress = pick(row, "reading progress").to_s.delete("%").to_f
        progress /= 100 if progress > 1
        Import::Entry.new(
          url: url,
          title: pick(row, :title),
          author: pick(row, :author),
          saved_at: parse_time(pick(row, "saved date", "created at", "saved at")),
          tags: split_tags(pick(row, "document tags", :tags)),
          archived: location == "archive",
          liked: location == "shortlist",
          progress: (progress if progress.positive?)
        )
      end
    end

    def highlight_entries(rows)
      rows.group_by { |row| pick(row, "book title", :title).to_s }.filter_map do |title, group|
        next if title.blank?
        highlights = group.filter_map do |row|
          text = pick(row, :highlight)
          next if text.blank?
          Import::Entry::Highlight.new(text: text, note: pick(row, :note), color: pick(row, :color), created_at: parse_time(pick(row, "highlighted at", :date)))
        end
        Import::Entry.new(title: title, author: pick(group.first, "book author", :author), highlights: highlights)
      end
    end
end
