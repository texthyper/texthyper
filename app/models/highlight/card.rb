# A highlight as a shareable image: the passage set large in Literata on
# a paper tint taken from the highlight's colour (or on ink), the note
# under it, the article and author below, a small wordmark. Rendered with
# libvips and the vendored fonts, so it looks the same everywhere.
class Highlight::Card
  SIZES = {
    "square" => [ 1080, 1080 ],
    "story" => [ 1080, 1920 ],
    "wide" => [ 1200, 630 ]
  }.freeze
  THEMES = %w[paper ink].freeze

  # Background tints per highlight colour, and the stronger accent for the
  # bar above the quote.
  TINTS = {
    "yellow" => { bg: "#f6ecc9", bar: "#d9a92f" },
    "green" => { bg: "#e3efdc", bar: "#5f9f5a" },
    "blue" => { bg: "#e0eaf7", bar: "#5a86c9" },
    "pink" => { bg: "#f7e2ea", bar: "#cf5f8e" },
    "purple" => { bg: "#ebe3f7", bar: "#8a63c9" }
  }.freeze
  INK = { bg: "#1a1a1a", text: "#ececec", soft: "#bdbdbd", muted: "#8f8f8f" }.freeze
  PAPER = { text: "#1f1d1a", soft: "#4b4640", muted: "#7a736a" }.freeze

  FONTS = {
    serif: Rails.root.join("vendor/fonts/Literata.ttf").to_s,
    sans: Rails.root.join("vendor/fonts/Geist.ttf").to_s
  }.freeze

  attr_reader :highlight, :article, :size, :theme

  def initialize(highlight, size: "square", theme: "paper", note: true)
    @highlight = highlight
    @article = highlight.article
    @size = SIZES.key?(size.to_s) ? size.to_s : "square"
    @theme = THEMES.include?(theme.to_s) ? theme.to_s : "paper"
    @note = note && highlight.comment.present?
  end

  def filename
    "#{article.display_title.parameterize.truncate(50, omission: "").presence || "highlight"}-#{highlight.id}-#{size}.png"
  end

  def to_png
    render.write_to_buffer(".png")
  end

  def render
    width, height = SIZES[size]
    pad = (width * 0.085).round
    inner = width - pad * 2
    tint = TINTS.fetch(highlight.color, TINTS["yellow"])
    colors = theme == "ink" ? INK.merge(bar: tint[:bar]) : PAPER.merge(tint)

    image = Vips::Image.black(width, height).new_from_image(rgb(colors[:bg])).copy(interpretation: :srgb)

    # Footer first, so the quote knows how much room it has.
    footer = footer_layers(inner, colors, width)
    footer_height = footer.sum { |layer, _| layer.height } + (footer.size - 1) * 10
    bar_height = 8
    gap = (height * 0.045).round
    available = height - pad * 2 - bar_height - gap - footer_height - gap

    quote, note = fit_text(inner, available, colors)

    y = pad
    bar = Vips::Image.black(72, bar_height).new_from_image(rgb(colors[:bar])).copy(interpretation: :srgb)
    image = image.composite2(bar, :over, x: pad, y: y)
    y += bar_height + gap
    image = image.composite2(quote, :over, x: pad, y: y)
    y += quote.height
    if note
      y += (height * 0.035).round
      image = image.composite2(note, :over, x: pad, y: y)
    end

    y = height - pad - footer_height
    footer.each do |layer, x|
      image = image.composite2(layer, :over, x: x, y: y)
      y += layer.height + 10
    end

    wordmark = text_layer("texthyper", font: "Geist Medium #{size == "wide" ? 20 : 24}", file: FONTS[:sans], width: 300, color: colors[:muted])
    image.composite2(wordmark, :over, x: width - pad - wordmark.width, y: height - pad - wordmark.height - 2)
  end

  private
    # The quote (and note) at the largest size that fits the space.
    def fit_text(inner, available, colors)
      base = size == "wide" ? 48 : 60
      text = "\u201C#{highlight.text}\u201D"
      base.step(26, -2) do |points|
        quote = text_layer(text, font: "Literata #{points}", file: FONTS[:serif], width: inner, color: colors[:text], spacing: (points * 0.28).round)
        note = @note ? text_layer(highlight.comment, font: "Geist #{[ (points * 0.5).round, 24 ].max}", file: FONTS[:sans], width: inner, color: colors[:soft], spacing: 8) : nil
        total = quote.height + (note ? note.height + 24 : 0)
        return [ quote, note ] if total <= available || points <= 26
      end
    end

    def footer_layers(inner, colors, width)
      layers = []
      title_size = size == "wide" ? 24 : 30
      meta_size = size == "wide" ? 20 : 26
      title = text_layer(article.display_title, font: "Geist Medium #{title_size}", file: FONTS[:sans], width: inner, color: colors[:text], lines: 2)
      layers << [ title, pad_for(width) ]
      meta = [ article.author, article.domain ].compact_blank.join("  ·  ")
      layers << [ text_layer(meta, font: "Geist #{meta_size}", file: FONTS[:sans], width: inner - 180, color: colors[:muted], lines: 1), pad_for(width) ] if meta.present?
      layers
    end

    def pad_for(width)
      (width * 0.085).round
    end

    # Text rendered through Pango as an RGBA layer in the given colour.
    def text_layer(text, font:, file:, width:, color:, spacing: 0, lines: nil)
      markup = CGI.escapeHTML(text.to_s.gsub(/\s+/, " ").strip)
      mask = Vips::Image.text(markup, font: font, fontfile: file, width: width, dpi: 72, align: :low, spacing: spacing)
      if lines
        line_height = Vips::Image.text("Ag", font: font, fontfile: file, dpi: 72).height + spacing
        max = line_height * lines + 4
        mask = mask.crop(0, 0, mask.width, [ max, mask.height ].min) if mask.height > max
      end
      mask.new_from_image(rgb(color)).bandjoin(mask).copy(interpretation: :srgb)
    end

    def rgb(hex)
      hex.delete("#").scan(/../).map { |pair| pair.to_i(16) }
    end
end
