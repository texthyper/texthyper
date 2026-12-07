# Raindrop.io's CSV: id,title,note,excerpt,url,folder,tags,created,cover,
# highlights,favorite. Highlights come as text separated by blank lines.
class Import::Raindrop < Import::Parser
  def entries
    entries = []
    each_file(/\.csv\z/i) do |_name, text|
      csv_rows(text).each do |row|
        url = pick(row, :url)
        next unless http_url?(url)
        folder = pick(row, :folder)
        entry = Import::Entry.new(
          url: url,
          title: pick(row, :title),
          excerpt: pick(row, :excerpt),
          saved_at: parse_time(pick(row, :created)),
          tags: split_tags(pick(row, :tags)),
          liked: truthy?(pick(row, :favorite)),
          folder: (folder if folder.present? && !folder.casecmp?("unsorted"))
        )
        pick(row, :highlights).to_s.split(/\n{2,}/).map(&:strip).reject(&:blank?).each do |passage|
          entry.highlights << Import::Entry::Highlight.new(text: passage)
        end
        entries << entry
      end
    end
    entries
  end
end
