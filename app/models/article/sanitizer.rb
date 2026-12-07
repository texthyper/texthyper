# Cleans extracted HTML into the subset the reader shows, whatever produced
# it: the safe-list sanitizer with an allowlist of article tags and
# attributes, then a pass to resolve URLs against the page, unwrap
# <picture>, drop tracking pixels and empty paragraphs.
module Article::Sanitizer
  TAGS = %w[
    p br hr h1 h2 h3 h4 h5 h6 a em strong b i u s small sub sup mark abbr cite q time span
    blockquote ul ol li dl dt dd pre code kbd samp var
    img figure figcaption picture source table thead tbody tfoot tr th td caption colgroup col
    div section article aside header footer details summary
  ].freeze
  ATTRIBUTES = %w[href src srcset alt title width height colspan rowspan datetime lang dir start reversed type open cite id].freeze

  # Formulas: presentation MathML only, which every reader's web view draws
  # itself. What is left out is what MathML sanitizer bypasses are built
  # from: annotation-xml (HTML inside a formula), mglyph, maction and links.
  # See scrub_math.
  MATH_TAGS = %w[
    math semantics mrow mi mn mo mtext ms mspace mfrac msqrt mroot mstyle merror mpadded mphantom menclose
    msub msup msubsup munder mover munderover mmultiscripts mprescripts none mtable mtr mtd
  ].freeze
  MATH_ATTRIBUTES = %w[
    display displaystyle scriptlevel mathvariant dir stretchy fence separator form lspace rspace minsize maxsize
    largeop movablelimits symmetric accent accentunder linethickness width height depth voffset
    columnspan rowspan columnalign rowalign columnspacing rowspacing notation
  ].freeze
  LONG_FORMULA = 40 # characters
  MATH_NAMESPACE = "http://www.w3.org/1998/Math/MathML"

  module_function

  def sanitize(html, base_url: nil)
    return "" if html.blank?
    # The safe-list sanitizer strips disallowed tags but keeps their text;
    # these must go with their contents.
    source = Nokogiri::HTML5.fragment(html)
    source.css("script, style, noscript, iframe, object, embed, form, svg, canvas, template, button, input, select, textarea, nav, [role=button], [role=navigation]").each(&:remove)
    source.css("img").each { |img| img.remove if chrome_image?(img) }
    source.css("table[role]").each { |table| unwrap_layout_table(table) if layout_table?(table) }
    # Old pages anchor footnotes with <a name>; the extractor carries those
    # through as #th-anchor: links (see lib/extractor), which become ids.
    source.css("a[name]").each { |a| a["id"] ||= a["name"] }
    source.css('a[href^="#th-anchor:"]').each do |a|
      a["id"] = a["href"].delete_prefix("#th-anchor:")
      a.remove_attribute("href")
    end
    prepare_math(source)
    clean = Rails::HTML5::SafeListSanitizer.new.sanitize(source.to_html, tags: TAGS + MATH_TAGS, attributes: ATTRIBUTES | MATH_ATTRIBUTES).to_s
    fragment = Nokogiri::HTML5.fragment(clean)
    scrub_math(fragment)

    base = (URI.parse(base_url) if base_url.present?) rescue nil
    unwrap_pictures(fragment)
    fragment.css("img").each do |img|
      if tracking_pixel?(img)
        img.remove
        next
      end
      img.remove_attribute("srcset")
      img["src"] = absolutize(img["src"], base)
      img.remove unless img["src"].to_s.match?(%r{\Ahttps?://})
      img["loading"] = "lazy"
    end
    # Ids stay (prefixed, so they cannot clash with the reader's own) and
    # links within the page keep pointing at them: that is how footnotes
    # open inline instead of leaving for the original site.
    fragment.css("[id]").each { |node| node["id"] = "th-#{node["id"]}" }
    fragment.css("a[href]").each do |a|
      href = a["href"].to_s.strip
      href = "##{href.split("#", 2).last}" if base && href.include?("#") && same_page?(href, base)
      if href.start_with?("#") && href.length > 1
        a["href"] = "#th-#{href.delete_prefix("#")}"
        a["data-footnote"] = ""
        next
      end
      a["href"] = absolutize(href, base)
      a.remove_attribute("href") unless a["href"].to_s.match?(%r{\A(https?:|mailto:)})
      a["rel"] = "noopener noreferrer"
      a["target"] = "_blank"
    end
    paragraphize(fragment)
    unwrap_cell_paragraphs(fragment)
    join_stranded_punctuation(fragment)
    drop_repeated_captions(fragment)
    drop_icon_items(fragment)
    space_footnotes(fragment)
    fragment.css("p, div, span").each do |node|
      node.remove if node.children.empty? || (node.text.strip.empty? && node.css("img, br, hr").empty? && node.name != "div")
    end
    fragment.to_html
  end

  # The safe-list sanitizer removes MathML it does not know together with
  # everything inside, so what may stay as other elements is rewritten
  # first: a labelled row is a row, an <maction> shows its first child, an
  # <mfenced> (which Chrome does not draw) becomes the brackets it stands
  # for, and any other unknown element leaves its children. A formula's
  # source (TeX), alternative renderings and glyph images go.
  def prepare_math(source)
    source.css("math annotation, math annotation-xml, math mglyph").each(&:remove)
    source.css("math mlabeledtr").each { |row| row.name = "mtr" }
    source.css("math maction").each { |action| action.replace(action.element_children.first || "") }
    source.css("math mfenced").each do |fenced|
      operator = ->(text) { Nokogiri::XML::Node.new("mo", source.document).tap { |mo| mo.content = text } }
      separators = (fenced["separators"] || ",").delete(" ").chars
      parts = fenced.element_children.to_a
      parts.each_with_index { |part, index| part.add_next_sibling(operator.(separators[index] || separators.last)) if separators.any? && index < parts.size - 1 }
      fenced.prepend_child(operator.(fenced["open"] || "("))
      fenced.add_child(operator.(fenced["close"] || ")"))
      fenced.name = "mrow"
      %w[ open close separators ].each { |attribute| fenced.remove_attribute(attribute) }
    end
    source.css("math *").each do |node|
      node.replace(node.children) if node.namespace&.href == MATH_NAMESPACE && MATH_TAGS.exclude?(node.name)
    end
  end

  # content_html is rendered as trusted HTML, so a formula is held to more
  # than the allowlist: inside <math> only MathML elements from MATH_TAGS
  # with attributes from MATH_ATTRIBUTES remain. Anything else there (HTML
  # the parser let into an <mtext>, a link, an id) is reduced to its text,
  # which leaves nothing a browser could read differently than we did.
  def scrub_math(fragment)
    math = ->(node) { node.namespace&.href == MATH_NAMESPACE && MATH_TAGS.include?(node.name) }
    in_formula = ->(node) { node.ancestors.any? { |ancestor| ancestor.name == "math" } }
    fragment.css("math").select(&math).each do |formula|
      # TeX nobody typeset: browsers draw no bare text in <math>, so it
      # reads as the text it is.
      next formula.replace(Nokogiri::XML::Text.new(formula.text, fragment.document)) if formula.element_children.empty?
      formula.css("*").reject(&math).each { |node| node.replace(Nokogiri::XML::Text.new(node.text, fragment.document)) if node.ancestors.include?(formula) }
      [ formula, *formula.css("*") ].each do |node|
        node.attribute_nodes.each { |attribute| attribute.remove unless MATH_ATTRIBUTES.include?(attribute.name) }
      end
    end
    align_math_columns(fragment)
    # A formula cannot wrap, and WebKit cannot scroll a <math> element, so
    # one that may be wider than the column sits in a wrapper that scrolls:
    # every display formula, and inline ones too long for a phone's line
    # (which the readers set on a line of their own on narrow screens only).
    fragment.css("math").each do |formula|
      next if in_formula.(formula)
      if formula["display"] == "block"
        formula.wrap(%(<span data-formula=""></span>))
      elsif formula.text.gsub(/\s/, "").length > LONG_FORMULA
        formula.wrap(%(<span data-formula="long"></span>))
      end
    end
    # MathML names outside a formula are not MathML.
    fragment.css(MATH_TAGS.join(", ")).each do |node|
      node.replace(node.children) unless math.(node) && (node.name == "math" || in_formula.(node))
    end
  end

  # columnalign="right left" on a table or row is MathML 3, which Chrome
  # ignores. Each cell gets its own side, which the readers' CSS reads.
  def align_math_columns(fragment)
    [ *fragment.css("mtr[columnalign]"), *fragment.css("mtable[columnalign]") ].each do |list|
      sides = list["columnalign"].split
      list.remove_attribute("columnalign")
      next if sides.empty?
      rows = list.name == "mtr" ? [ list ] : list.element_children.select { |row| row.name == "mtr" }
      rows.each do |row|
        row.element_children.each_with_index { |cell, column| cell["columnalign"] ||= sides[column] || sides.last }
      end
    end
    fragment.css("[columnalign]").each { |cell| cell.remove_attribute("columnalign") unless cell.name == "mtd" && %w[ left right center ].include?(cell["columnalign"]) }
  end

  BLOCK_SELECTOR = "p, div, figure, ul, ol, dl, blockquote, pre, table, h1, h2, h3, h4, h5, h6"

  # A table that says it is layout (role="presentation") and lays blocks of
  # content side by side in one row. Tables with more rows, or with only a
  # few words per cell (a numbered equation), keep their shape.
  def layout_table?(table)
    own = ->(node) { node.ancestors("table").first == table }
    %w[ presentation none ].include?(table["role"].to_s.downcase) &&
      table.css("tr").count(&own) == 1 &&
      table.css("td, th").select(&own).any? { |cell| cell.at_css(BLOCK_SELECTOR) }
  end

  # Side by side squeezes each cell into a narrow column on a phone; the
  # cells become plain blocks in reading order.
  def unwrap_layout_table(table)
    own = ->(node) { node.ancestors("table").first == table }
    table.css("colgroup").select(&own).each(&:remove)
    table.css("tbody, thead, tfoot, tr").select(&own).each { |row| row.replace(row.children) }
    [ table, *table.css("td, th, caption").select(&own) ].each do |node|
      node.name = "div"
      %w[ colspan rowspan width height ].each { |attribute| node.remove_attribute(attribute) }
    end
  end

  # "<h1>Welcome to Wikipedia</h1>," reads as one line on the site and as a
  # comma on a line of its own here.
  def join_stranded_punctuation(fragment)
    fragment.css("h1, h2, h3, h4, h5, h6").each do |heading|
      stranded = heading.next_sibling
      next unless stranded&.text? && stranded.text.strip.match?(/\A[,.:;]\z/)
      next if stranded.next_sibling && (stranded.next_sibling.text? || LOOSE_TAGS.include?(stranded.next_sibling.name))
      heading.add_child(Nokogiri::XML::Text.new(stranded.text.strip, fragment.document))
      stranded.remove
    end
  end

  # The extractor captions a bare image with its alt text; when the page's
  # own caption follows the figure and says the same, it shows twice.
  def drop_repeated_captions(fragment)
    fragment.css("figure").each do |figure|
      caption = figure.at_css("figcaption")&.text.to_s.squish
      repeat = figure.next_element
      repeat.remove if caption.present? && repeat&.name == "p" && repeat.text.squish == caption
    end
  end

  ICON_SIZE = 64

  # List items whose text the extractor dropped as navigation, leaving a
  # bullet with a small unlabelled icon.
  def drop_icon_items(fragment)
    fragment.css("li").each do |item|
      images = item.css("img")
      item.remove if images.any? && item.text.strip.empty? && images.all? { |img| icon?(img) }
    end
    fragment.css("ul, ol").each { |list| list.remove if list.element_children.empty? && list.text.strip.empty? }
  end

  def icon?(img)
    img["alt"].blank? && [ img["width"], img["height"] ].all? { |size| size.to_s.match?(/\A\d+\z/) && size.to_i <= ICON_SIZE }
  end

  # Two footnote references in a row read as one number ("45") without the
  # brackets the site puts around them. A plain space, so the text counts
  # the same wherever highlights are anchored (Article::Archive, reader.js).
  def space_footnotes(fragment)
    fragment.css("sup + sup").each do |reference|
      previous = reference.previous_sibling
      next unless previous.name == "sup" && previous.at_css("a[data-footnote]") && reference.at_css("a[data-footnote]")
      reference.add_previous_sibling(Nokogiri::XML::Text.new(" ", fragment.document))
    end
  end

  LOOSE_TAGS = %w[br a em strong b i u s small sub sup mark abbr cite q time span code kbd samp var img math].freeze

  # Pages laid out with <br><br> instead of <p> (paulgraham.com) arrive as
  # one run of loose text. Each stretch between double breaks becomes a
  # paragraph; a single break stays a line break inside it.
  def paragraphize(fragment)
    [ fragment, *fragment.css("div, section, article, blockquote, td") ].each do |container|
      children = container.children.to_a
      next unless children.any? { |node| node.text? && node.text.strip.present? } && double_break?(children)

      run = []
      children.each do |node|
        if !node.text? && LOOSE_TAGS.exclude?(node.name)
          wrap_paragraph(run)
          run = []
        elsif node.name == "br" && run.reject { |earlier| blank_text?(earlier) }.last&.name == "br"
          node.remove
          wrap_paragraph(run)
          run = []
        else
          run << node
        end
      end
      wrap_paragraph(run)
    end
  end

  # Pandoc writes every table cell as a paragraph, which gives each row a
  # paragraph's margin. A cell that holds one paragraph holds its text.
  def unwrap_cell_paragraphs(fragment)
    fragment.css("td, th").each do |cell|
      content = cell.children.reject { |node| blank_text?(node) }
      content.first.replace(content.first.children) if content.one? && content.first.name == "p" && content.first.attributes.empty?
    end
  end

  def double_break?(nodes)
    nodes.reject { |node| blank_text?(node) }.each_cons(2).any? { |first, second| first.name == "br" && second.name == "br" }
  end

  def blank_text?(node)
    node.text? && node.text.strip.empty?
  end

  def wrap_paragraph(run)
    run.pop.remove while run.any? && (run.last.name == "br" || blank_text?(run.last))
    run.shift.remove while run.any? && (run.first.name == "br" || blank_text?(run.first))
    return if run.empty?
    run.first.content = run.first.text.lstrip if run.first.text?
    run.last.content = run.last.text.rstrip if run.last.text?

    paragraph = run.first.add_previous_sibling(Nokogiri::XML::Node.new("p", run.first.document))
    run.each { |node| paragraph.add_child(node) }
  end

  # The plain text of article HTML, whitespace collapsed, for search and
  # word counts. Block elements become spaces so words don't run together.
  def text_of(html)
    fragment = Nokogiri::HTML5.fragment(html.to_s)
    fragment.css("p, div, br, li, h1, h2, h3, h4, h5, h6, blockquote, pre, tr, figcaption, dt, dd").each { |node| node.add_next_sibling(Nokogiri::XML::Text.new(" ", fragment.document)) }
    fragment.text.squish
  end

  CONTAINER_TAGS = %w[p div section article aside header footer figure figcaption details summary table thead tbody tfoot tr caption dl dt dd].freeze

  # Article HTML as plain Markdown for a language model to read (the MCP
  # server's read_article): headings, paragraphs, lists, quotes and code
  # blocks keep their shape; images, links and inline styling are dropped.
  def markdown_of(html)
    blocks = []
    markdown_blocks(Nokogiri::HTML5.fragment(html.to_s), blocks)
    blocks.join("\n\n")
  end

  def markdown_blocks(node, blocks, prefix = "")
    line = +""
    flush = -> { blocks << "#{prefix}#{line.squish}" if line.present?; line = +"" }
    node.children.each do |child|
      case child.name
      when "text" then line << child.text
      when "br", "td", "th" then line << " " << child.text << " "
      when "img", "comment" then nil
      when /\Ah([1-6])\z/
        flush.call
        blocks << "#{prefix}#{"#" * $1.to_i} #{child.text.squish}" if child.text.present?
      when "pre"
        flush.call
        blocks << "```\n#{child.text.strip}\n```"
      when "ul", "ol"
        flush.call
        child.element_children.select { |item| item.name == "li" }.each.with_index(1) do |item, number|
          blocks << "#{prefix}#{child.name == "ol" ? "#{number}." : "-"} #{item.text.squish}" if item.text.present?
        end
      when "blockquote"
        flush.call
        markdown_blocks(child, blocks, "#{prefix}> ")
      when "hr"
        flush.call
        blocks << "---"
      when *CONTAINER_TAGS
        flush.call
        markdown_blocks(child, blocks, prefix)
      else
        line << child.text
      end
    end
    flush.call
  end

  # Whether a link's target is the page itself (only the fragment differs).
  def same_page?(href, base)
    target = URI.parse(href.split("#", 2).first.to_s)
    return true if target.to_s.blank?
    resolved = base.merge(target)
    resolved.host == base.host && resolved.path.chomp("/") == base.path.chomp("/") && resolved.query == base.query
  rescue URI::InvalidURIError
    false
  end

  def unwrap_pictures(fragment)
    fragment.css("picture").each do |picture|
      img = picture.at_css("img")
      if img
        if img["src"].blank?
          source = picture.at_css("source[srcset]")
          img["src"] = source["srcset"].to_s.split(",").first.to_s.split.first if source
        end
        picture.replace(img)
      else
        picture.remove
      end
    end
    fragment.css("source").each(&:remove)
  end

  CHROME_PATTERN = /\b(icon|logo|avatar|emoji|badge|toggle|share|social|sprite|arrow|bullet)\b/i

  # Theme toggles, share buttons, logos: images whose own or parent's class
  # says what they are, before the sanitizer strips the classes.
  def chrome_image?(img)
    [ img["class"], img.parent&.[]("class"), img["alt"] ].compact.any? { |value| value.match?(CHROME_PATTERN) }
  end

  def tracking_pixel?(img)
    width = img["width"].to_i
    height = img["height"].to_i
    (img["width"].present? && width <= 2) || (img["height"].present? && height <= 2)
  end

  def absolutize(url, base)
    url = url.to_s.strip
    return url if url.blank? || base.nil?
    URI.join(base, url).to_s
  rescue URI::Error
    url
  end
end
