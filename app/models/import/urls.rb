# A plain text (or Markdown) file: every http(s) URL in it is saved. A
# line like "Title: https://..." or "[Title](https://...)" keeps the title.
class Import::Urls < Import::Parser
  def entries
    seen = {}
    each_file(/\.(txt|md|markdown|text)\z/i) do |_name, text|
      text.each_line do |line|
        line = line.strip
        next if line.blank?
        if (match = line.match(/\A\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/))
          seen[match[2]] ||= Import::Entry.new(url: match[2], title: match[1])
        elsif (match = line.match(/\A(.+?)[\s:—-]+(https?:\/\/\S+)\z/))
          seen[match[2]] ||= Import::Entry.new(url: match[2], title: match[1].strip.presence)
        else
          line.scan(%r{https?://[^\s<>"')\]]+}).each { |url| seen[url] ||= Import::Entry.new(url: url) }
        end
      end
    end
    seen.values
  end
end
