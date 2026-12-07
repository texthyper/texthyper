# What every parser produces: one saved page, with whatever the source knew
# about it. Only url is required (Kindle and Readwise highlight files have
# no URL; their entries carry a title and highlights and are matched to
# articles already in the library).
class Import::Entry < Struct.new(
  :url, :title, :author, :excerpt, :saved_at, :published_at, :tags, :folder,
  :archived, :liked, :progress, :content_html, :highlights,
  keyword_init: true
)
  def initialize(**attributes)
    super
    self.tags ||= []
    self.highlights ||= []
    self.archived = false if archived.nil?
    self.liked = false if liked.nil?
  end

  # One highlight the source carried for this entry. position/quote are set
  # by Texthyper's own export; location is the Kindle location, used to
  # pair notes with highlights.
  class Highlight < Struct.new(:text, :note, :color, :created_at, :position, :quote, :location, keyword_init: true)
    def initialize(**attributes)
      super
      self.text = text.to_s.gsub(/\s+/, " ").strip
      self.note = nil if note.blank?
      self.color = ::Highlight::COLORS.include?(color.to_s) ? color.to_s : "yellow"
    end
  end
end
