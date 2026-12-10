# A library import from another app's export file. The file is attached,
# ImportJob parses it with the source's parser (app/models/import/*.rb)
# into Import::Entry records and saves them as articles; the file is purged
# afterwards. Articles already saved (same normalized URL) are skipped, but
# highlights the file carries for them are still merged in, and the file's
# text replaces a fetch that failed.
class Import < ApplicationRecord
  SOURCES = {
    "pocket" => "Pocket (CSV or the zip Pocket sent, or the old HTML export)",
    "instapaper" => "Instapaper (CSV or the GDPR export zip)",
    "readwise" => "Readwise Reader (documents CSV) or Readwise highlights CSV",
    "matter" => "Matter (the export zip, or the Obsidian folder of .md files)",
    "omnivore" => "Omnivore (the export zip)",
    "goodlinks" => "GoodLinks (JSON)",
    "wallabag" => "wallabag (JSON)",
    "raindrop" => "Raindrop.io (CSV)",
    "bookmarks" => "Browser bookmarks or Safari Reading List (HTML)",
    "kindle" => "Kindle highlights (My Clippings.txt or a notebook HTML export)",
    "csv" => "Any CSV with a URL column",
    "urls" => "A text file with one URL per line",
    "texthyper" => "Texthyper export (articles.json or the zip)"
  }.freeze
  STATUSES = %w[pending running done failed].freeze
  MAX_FILE_SIZE = 200.megabytes

  belongs_to :user
  has_one_attached :file

  validates :source, inclusion: { in: SOURCES.keys.push("auto") }
  validates :status, inclusion: { in: STATUSES }
  validate :file_present_and_small, on: :create

  scope :recent, -> { order(created_at: :desc) }

  def self.detect_source(filename, io)
    Import::Detector.new(filename, io).source
  end

  def pending? = status == "pending"
  def running? = status == "running"
  def done? = status == "done"
  def failed? = status == "failed"
  def finished? = done? || failed?

  def source_name
    SOURCES.key?(source) ? SOURCES[source].split(" (").first : source
  end

  def run_later
    ImportJob.perform_later(self)
  end

  # Parses and imports the attached file; called by ImportJob.
  def run
    update!(status: "running", error_message: nil)
    entries = nil
    file.open do |io|
      self.source = Import.detect_source(filename, io) if source == "auto"
      entries = parser_class.new(io, filename: filename).entries
    end
    Import::Writer.new(self).write(entries)
    update!(status: "done")
  rescue => error
    update!(status: "failed", error_message: error.message.truncate(250))
    Rails.error.report(error, handled: true, context: { import_id: id, source: source })
  ensure
    file.purge_later if file.attached?
  end

  def parser_class
    "Import::#{source.camelize}".constantize
  end

  private
    def file_present_and_small
      errors.add(:file, "is required") and return unless file.attached?
      errors.add(:file, "is larger than 200 MB") if file.blob.byte_size > MAX_FILE_SIZE
    end
end
