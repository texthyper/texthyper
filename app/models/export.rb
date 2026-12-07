# A download of the whole library, built in ExportJob and attached as a
# zip. One export per user is kept; starting a new one replaces it.
#
# The zip holds the same library in every shape another app accepts:
# articles.csv in Pocket's format (Instapaper, Readwise, Matter and most
# others import it), articles.json with everything including highlights
# and positions (Texthyper imports it back), highlights.csv in Readwise's
# import format, highlights.md grouped by article, bookmarks.html for
# browsers and Raindrop, and the archived article HTML (with the archived
# images when with_images) so nothing depends on the original site.
class Export < ApplicationRecord
  STATUSES = %w[pending running done failed].freeze

  belongs_to :user
  has_one_attached :file

  validates :status, inclusion: { in: STATUSES }

  def pending? = status == "pending"
  def running? = status == "running"
  def done? = status == "done"
  def failed? = status == "failed"
  def finished? = done? || failed?

  def build_later
    ExportJob.perform_later(self)
  end

  def filename
    "texthyper-export-#{created_at.to_date.iso8601}.zip"
  end

  # Writes the zip to a tempfile and attaches it; called by ExportJob.
  def build
    update!(status: "running", error_message: nil)
    Tempfile.create([ "texthyper-export", ".zip" ]) do |tempfile|
      tempfile.binmode
      builder = Export::Builder.new(user, with_images: with_images)
      builder.write_to(tempfile.path)
      file.attach(io: File.open(tempfile.path), filename: filename, content_type: "application/zip")
      update!(status: "done", articles_count: builder.articles_count, highlights_count: builder.highlights_count)
    end
  rescue => error
    update!(status: "failed", error_message: error.message.truncate(250))
    Rails.error.report(error, handled: true, context: { export_id: id })
  end
end
