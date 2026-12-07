# Kindle highlights, for articles sent to the Kindle as EPUBs. Two formats:
#
# "My Clippings.txt" from the device (documents/My Clippings.txt over USB):
# entries separated by "==========", each a title line "Title (Author)", a
# line "- Your Highlight on page 3 | Location 45-47 | Added on Monday, ...",
# a blank line and the text. "Your Note" entries at the same location are
# attached to the preceding highlight as its comment.
#
# The notebook export the Kindle app emails (an HTML file): bookTitle,
# noteHeading ("Highlight (yellow) - Page 3 · Location 45" or "Note - ...")
# and noteText divs.
#
# Entries have no URL; Import::Writer matches them to articles by title and
# anchors each passage in the article text.
class Import::Kindle < Import::Parser
  COLORS = { "yellow" => "yellow", "blue" => "blue", "pink" => "pink", "orange" => "yellow" }.freeze

  def entries
    books = Hash.new { |hash, title| hash[title] = Import::Entry.new(title: title, highlights: []) }
    each_file(/\.(txt|html?)\z/i) do |name, text|
      if name.match?(/\.html?\z/i) || text.lstrip.start_with?("<")
        parse_notebook(text, books)
      else
        parse_clippings(text, books)
      end
    end
    raise Import::Error, "No highlights found. Upload My Clippings.txt from the Kindle, or the notebook HTML the Kindle app exports." if books.empty?
    books.values.each { |entry| entry.highlights.reject! { |highlight| highlight.text.blank? } }.reject { |entry| entry.highlights.empty? }
  end

  private
    def parse_clippings(text, books)
      text.split(/^={5,}\s*$/).each do |block|
        lines = block.strip.lines.map(&:rstrip)
        next if lines.size < 2
        title_line, meta = lines.shift, lines.shift
        title, author = split_title(title_line)
        kind = meta[/\A-\s*Your (Highlight|Note|Bookmark|Clip)/i, 1]&.downcase
        next unless %w[highlight note].include?(kind)
        location = meta[/Location (\d+)/i, 1].to_i
        added = parse_time(meta[/Added on (.+)\z/i, 1]&.sub(/\A\w+,\s*/, ""))
        body = lines.join("\n").strip
        next if body.blank?
        entry = books[title]
        entry.author ||= author
        if kind == "highlight"
          entry.highlights << Import::Entry::Highlight.new(text: body, created_at: added, location: location)
        else
          attach_note(entry, body, location)
        end
      end
    end

    def parse_notebook(text, books)
      document = Nokogiri::HTML5(text)
      title = document.at_css(".bookTitle")&.text&.strip.presence || document.at_css("title")&.text&.strip.presence || "Kindle notebook"
      author = document.at_css(".authors")&.text&.strip.presence
      entry = books[title]
      entry.author ||= author
      document.css(".noteHeading").each do |heading|
        body = heading.next_element
        body = body.next_element while body && !body["class"].to_s.include?("noteText")
        next unless body
        label = heading.text.strip
        location = label[/Location (\d+)/i, 1].to_i
        if label.match?(/\AHighlight/i)
          color = COLORS[heading.at_css("[class^=highlight_]")&.text&.strip&.downcase]
          entry.highlights << Import::Entry::Highlight.new(text: body.text, color: color, location: location)
        elsif label.match?(/\ANote/i)
          attach_note(entry, body.text.strip, location)
        end
      end
    end

    # A note belongs to the highlight at the same (or closest earlier) location.
    def attach_note(entry, note, location)
      target = entry.highlights.reverse.find { |highlight| highlight.location.to_i <= location } || entry.highlights.last
      return unless target
      target.note = [ target.note, note ].compact.join("\n")
    end

    def split_title(line)
      line = line.strip.delete_prefix("\uFEFF")
      if (match = line.match(/\A(.+?)\s*\(([^()]+)\)\s*\z/))
        [ match[1].strip, match[2].strip ]
      else
        [ line, nil ]
      end
    end
end
