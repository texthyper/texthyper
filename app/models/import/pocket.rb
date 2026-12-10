# Pocket's export: a CSV (title,url,time_added,tags,status, tags separated
# by |, status unread/archive), possibly several of them in the zip Pocket
# mailed out in 2025, or the older ril_export.html, which is a bookmarks
# file with time_added and tags attributes under "Unread" and "Read
# Archive" headings (handled by Import::Bookmarks). Other HTML in a zip,
# such as saved article pages, is not a list of links and is skipped.
class Import::Pocket < Import::Parser
  def entries
    entries = []
    each_file(/\.(csv|html?)\z/i) do |name, text|
      if name.match?(/\.html?\z/i)
        entries.concat Import::Bookmarks.new(StringIO.new(text), filename: name).entries if Import::Bookmarks.file?(text)
      else
        entries.concat csv_entries(text)
      end
    end
    entries
  end

  private
    def csv_entries(text)
      csv_rows(text).filter_map do |row|
        url = pick(row, :url)
        next unless http_url?(url)
        Import::Entry.new(
          url: url,
          title: pick(row, :title),
          saved_at: parse_time(pick(row, :time_added)),
          tags: split_tags(pick(row, :tags), "|"),
          archived: pick(row, :status).to_s.downcase.start_with?("archive", "read")
        )
      end
    end
end
