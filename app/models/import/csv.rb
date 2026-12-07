# Any CSV with a URL column. Title, tags, date, folder, archived/read and
# starred/favorite/liked columns are used when present. Matter's and other
# apps' CSV exports land here when they have no dedicated parser.
class Import::Csv < Import::Parser
  URL_COLUMNS = %w[url link href address source\ url original\ url].freeze

  def entries
    entries = []
    each_file(/\.(csv|txt)\z/i) do |_name, text|
      rows = csv_rows(text)
      next if rows.empty?
      url_column = URL_COLUMNS.find { |column| rows.first.key?(column) } or raise Import::Error, "No URL column found (looked for #{URL_COLUMNS.join(", ")})."
      rows.each do |row|
        url = row[url_column].to_s.strip
        next unless http_url?(url)
        status = pick(row, :status, :state, :location).to_s.downcase
        entries << Import::Entry.new(
          url: url,
          title: pick(row, :title, :name),
          author: pick(row, :author),
          excerpt: pick(row, :excerpt, :description, :summary),
          saved_at: parse_time(pick(row, :time_added, :saved_at, "saved date", :created, :created_at, :date, :timestamp, :added)),
          tags: split_tags(pick(row, :tags, "document tags", :labels)),
          folder: pick(row, :folder, :collection),
          archived: status.match?(/archive|read\z|done/) || truthy?(pick(row, :archived, :read)),
          liked: status == "starred" || truthy?(pick(row, :starred, :favorite, :favourite, :liked))
        )
      end
    end
    entries
  end
end
