# Netscape bookmark files: what Safari (including the Reading List),
# Chrome, Firefox and Pocket's old ril_export.html produce. Links carry
# ADD_DATE or TIME_ADDED (Unix seconds) and sometimes TAGS; the nearest
# heading names the folder. Pocket's "Read Archive" heading and Safari's
# built-in folders are recognised and not turned into folders.
class Import::Bookmarks < Import::Parser
  BUILT_IN_FOLDERS = /\A(bookmarks( bar| menu| toolbar)?|other bookmarks|mobile bookmarks|favou?rites|reading list|unread|read archive|imported|toolbar)\z/i

  def self.file?(text)
    text.match?(/<!DOCTYPE NETSCAPE-Bookmark|<DT>|time_added=/i)
  end

  def entries
    entries = []
    each_file(/\.html?\z/i) do |_name, text|
      next if zip? && !self.class.file?(text)
      document = Nokogiri::HTML5(text)
      document.css("a[href]").each do |link|
        url = link["href"].to_s.strip
        next unless http_url?(url)
        heading = heading_for(link)
        entries << Import::Entry.new(
          url: url,
          title: link.text.strip.presence,
          saved_at: parse_time(link["add_date"] || link["time_added"]),
          tags: split_tags(link["tags"]),
          archived: heading.to_s.match?(/\b(archive|read)\b/i) && !heading.to_s.match?(/unread|reading list/i),
          folder: (heading if heading.present? && !heading.match?(BUILT_IN_FOLDERS))
        )
      end
    end
    entries
  end

  private
    # The heading of the list the link sits in, or the last heading before it.
    def heading_for(link)
      list = link.ancestors("dl, ul, ol").first
      before = list&.previous_element
      heading = before if before && before.name.match?(/\Ah[1-3]\z/)
      heading ||= before.at_css("h1, h2, h3") if before&.name == "dt"
      heading ||= link.xpath("preceding::*[self::h1 or self::h2 or self::h3][1]").first
      heading&.text&.strip
    end
end
