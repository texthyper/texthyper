# Guesses the source of an upload from its name and first bytes, for the
# "Let Texthyper work it out" option.
class Import::Detector
  attr_reader :filename, :io

  def initialize(filename, io)
    @filename = filename.to_s
    @io = io
  end

  def source
    io.rewind
    head = io.read(64.kilobytes).to_s.b
    io.rewind
    return from_zip if head.start_with?("PK\x03\x04".b)

    text = head.dup.force_encoding(Encoding::UTF_8).scrub.delete_prefix("\uFEFF")
    case
    when filename.match?(/clippings/i) || text.match?(/^- Your (Highlight|Note|Bookmark) /) then "kindle"
    when text.lstrip.start_with?("<") && text.match?(/noteHeading|bookTitle/) then "kindle"
    when text.lstrip.start_with?("<") && text.match?(/<!DOCTYPE NETSCAPE-Bookmark|<DT>|time_added=/i) then text.match?(/time_added=/i) ? "pocket" : "bookmarks"
    when text.lstrip.start_with?("[", "{") then from_json(text)
    when text.lstrip.start_with?("#") && text.match?(/^##\s+Highlights/i) then "matter"
    when csv_header(text) then from_csv(csv_header(text))
    when text.match?(%r{https?://}) then "urls"
    else raise Import::Error, "Could not tell what kind of file this is. Pick the source from the list."
    end
  end

  private
    def from_zip
      names = []
      csv_text = nil
      Zip::File.open_buffer(io.read) do |zip|
        zip.each do |entry|
          names << entry.name
          csv_text ||= entry.get_input_stream.read(4.kilobytes).to_s.force_encoding(Encoding::UTF_8).scrub.delete_prefix("\uFEFF") if entry.name.match?(/\.csv\z/i) && !File.basename(entry.name).start_with?(".")
        end
      end
      io.rewind
      case
      when names.any? { |name| name.match?(/metadata.*\.json\z/i) } then "omnivore"
      when names.any? { |name| name.match?(/articles\.json\z/i) } then "texthyper"
      when names.any? { |name| name.match?(%r{(\A|/)bookmarks\.csv\z}i) } && names.any? { |name| name.match?(%r{(\A|/)(highlights\.csv|permanent_archive/)}i) } then "instapaper"
      when names.any? { |name| name.match?(Import::Matter::HISTORY) || name.match?(/\.md\z/i) } then "matter"
      when csv_text then from_zipped_csv(csv_text)
      when names.any? { |name| name.match?(/\.html?\z/i) } then "bookmarks"
      else raise Import::Error, "The zip has no files Texthyper can import."
      end
    end

    # Pocket's zip is the usual one; other apps' zips (Matter's data export)
    # carry a CSV whose header says what it is.
    def from_zipped_csv(text)
      columns = csv_header(text)
      columns && (columns & %w[time_added status]).size < 2 && (columns & Import::Csv::URL_COLUMNS).any? ? from_csv(columns) : "pocket"
    end

    def from_json(text)
      case
      when text.match?(/"is_archived"|"is_starred"|"annotations"/) then "wallabag"
      when text.match?(/"addedAt"|"readAt"|"starred"/) then "goodlinks"
      when text.match?(/"content_version"|"saved_at"|"highlights_count"/) then "texthyper"
      when text.match?(/"savedAt"|"labels"|"readingProgress"/) then "omnivore"
      else "goodlinks"
      end
    end

    def csv_header(text)
      first = text.lines.first.to_s.strip.downcase
      return nil unless first.include?(",")
      first.split(",").map { |column| column.strip.delete('"') }
    end

    def from_csv(columns)
      case
      when (columns & %w[time_added status]).size == 2 then "pocket"
      when columns.include?("selection") && columns.include?("folder") then "instapaper"
      when columns.include?("highlight") && columns.any? { |column| column.start_with?("book") } then "readwise"
      when columns.include?("document tags") || columns.include?("saved date") then "readwise"
      when columns.include?("excerpt") && columns.include?("cover") then "raindrop"
      when (columns & Import::Csv::URL_COLUMNS).any? then "csv"
      else raise Import::Error, "The CSV has no URL column. Pick the source from the list or add a url column."
      end
    end
end
