# Shared plumbing for the per-source parsers: reading the upload (a zip or a
# single file), CSV with tolerant headers, and date parsing. Subclasses
# implement #entries.
class Import::Parser
  attr_reader :io, :filename

  def initialize(io, filename: nil)
    @io = io
    @filename = filename.to_s
  end

  def entries
    raise NotImplementedError
  end

  private
    def zip?
      io.rewind
      magic = io.read(4)
      io.rewind
      magic == "PK\x03\x04".b
    end

    # Yields [name, content] for each file in the zip matching the pattern,
    # or [filename, content] for a plain upload.
    def each_file(pattern = nil)
      io.rewind
      if zip?
        Zip::File.open_buffer(io.read) do |zip|
          zip.each do |entry|
            next if entry.directory? || entry.name.start_with?("__MACOSX") || File.basename(entry.name).start_with?(".")
            next if pattern && !entry.name.match?(pattern)
            yield entry.name, read_text(entry.get_input_stream.read)
          end
        end
      else
        yield filename, read_text(io.read)
      end
    end

    def read_text(bytes)
      text = bytes.to_s.dup.force_encoding(Encoding::UTF_8)
      text = text.encode(Encoding::UTF_8, Encoding::ISO_8859_1) unless text.valid_encoding?
      text.delete_prefix("\uFEFF")
    end

    def whole_file
      io.rewind
      read_text(io.read)
    end

    # Rows as hashes with downcased, squished header names.
    def csv_rows(text)
      table = CSV.parse(text, headers: true, liberal_parsing: true, skip_blanks: true)
      table.map { |row| row.to_h.transform_keys { |key| key.to_s.strip.downcase.squish } }
    rescue CSV::MalformedCSVError => error
      raise Import::Error, "The CSV could not be read: #{error.message}"
    end

    def pick(row, *keys)
      keys.each do |key|
        value = row[key.to_s.downcase]
        return value.to_s.strip if value.present?
      end
      nil
    end

    def parse_time(value)
      return nil if value.blank?
      string = value.to_s.strip
      if string.match?(/\A\d{9,13}(\.\d+)?\z/)
        number = string.to_f
        number /= 1000 if number > 10**11 # milliseconds
        return Time.zone.at(number)
      end
      Time.zone.parse(string)
    rescue ArgumentError
      nil
    end

    def split_tags(value, separator = /[|,;]/)
      value.to_s.split(separator).map(&:strip).reject(&:blank?)
    end

    def truthy?(value)
      ActiveModel::Type::Boolean.new.cast(value.to_s.strip.downcase.presence) == true
    end

    def http_url?(value)
      value.to_s.match?(%r{\Ahttps?://\S+\z}i)
    end
end

class Import::Error < StandardError; end
