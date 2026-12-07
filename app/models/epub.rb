# An EPUB 3 of one article or a digest of several, with the archived images
# embedded, for e-readers and Send to Kindle. Each article is one chapter
# whose heading is its title, so Kindle clippings name the article (or the
# digest; Import::Kindle falls back to matching the passage in the text).
# Written by hand: mimetype first and stored, container.xml, a package
# document with an NCX as well as the nav document for older Kindles.
class Epub
  STYLE = <<~CSS
    body { font-family: Georgia, serif; line-height: 1.5; margin: 0 1em; }
    h1 { font-size: 1.6em; line-height: 1.2; margin: 1.2em 0 0.3em; }
    .byline { color: #555; font-size: 0.9em; margin: 0 0 1.5em; }
    img { max-width: 100%; height: auto; }
    figure { margin: 1.5em 0; text-align: center; }
    figcaption { color: #555; font-size: 0.85em; }
    pre { white-space: pre-wrap; font-size: 0.85em; }
    blockquote { margin: 1em 1.5em; font-style: italic; }
    hr { border: 0; border-top: 1px solid #ccc; margin: 2em 0; }
  CSS

  attr_reader :articles, :title

  def initialize(articles, title: nil)
    @articles = Array(articles)
    @title = title.presence || (@articles.size == 1 ? @articles.first.display_title : "Texthyper digest, #{I18n.l(Date.current, format: :long)}")
    @images = {}
  end

  def filename
    "#{title.parameterize.truncate(80, omission: "").presence || "article"}.epub"
  end

  def creator
    return "Texthyper" if articles.size != 1
    article = articles.first
    article.author.presence || article.site_name.presence || article.domain.to_s
  end

  # The EPUB as a binary string.
  def to_s
    buffer = Zip::OutputStream.write_buffer(::StringIO.new("".b), suppress_extra_fields: true) do |zip|
      zip.put_next_entry("mimetype", "", nil, Zip::Entry::STORED)
      zip.write "application/epub+zip"
      zip.put_next_entry("META-INF/container.xml")
      zip.write container_xml
      chapters = articles.each_with_index.map { |article, index| [ "chapter-#{index + 1}.xhtml", chapter_xhtml(article, index + 1) ] }
      zip.put_next_entry("OEBPS/content.opf")
      zip.write package_opf(chapters)
      zip.put_next_entry("OEBPS/nav.xhtml")
      zip.write nav_xhtml(chapters)
      zip.put_next_entry("OEBPS/toc.ncx")
      zip.write toc_ncx(chapters)
      zip.put_next_entry("OEBPS/style.css")
      zip.write STYLE
      chapters.each do |name, xhtml|
        zip.put_next_entry("OEBPS/#{name}")
        zip.write xhtml
      end
      @images.each do |path, (bytes, _type)|
        zip.put_next_entry("OEBPS/#{path}")
        zip.write bytes
      end
    end
    buffer.string
  end

  private
    def identifier
      @identifier ||= "urn:uuid:#{Digest::UUID.uuid_v5(Digest::UUID::URL_NAMESPACE, articles.map { |article| "#{article.id}:#{article.content_version}" }.join("|"))}"
    end

    def container_xml
      <<~XML
        <?xml version="1.0" encoding="UTF-8"?>
        <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
          <rootfiles>
            <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
          </rootfiles>
        </container>
      XML
    end

    def package_opf(chapters)
      # EPUB 3 wants a chapter with formulas declared as such.
      items = chapters.map do |name, xhtml|
        %(<item id="#{name.delete_suffix(".xhtml")}" href="#{name}" media-type="application/xhtml+xml"#{' properties="mathml"' if xhtml.include?(Article::Sanitizer::MATH_NAMESPACE)}/>)
      end
      items += @images.map { |path, (_bytes, type)| %(<item id="#{path.parameterize}" href="#{path}" media-type="#{type}"/>) }
      spine = chapters.map { |name, _| %(<itemref idref="#{name.delete_suffix(".xhtml")}"/>) }
      <<~XML
        <?xml version="1.0" encoding="UTF-8"?>
        <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id" xml:lang="en">
          <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
            <dc:identifier id="id">#{identifier}</dc:identifier>
            <dc:title>#{escape(title)}</dc:title>
            <dc:creator>#{escape(creator)}</dc:creator>
            <dc:language>en</dc:language>
            <dc:publisher>Texthyper</dc:publisher>
            #{articles.size == 1 ? %(<dc:source>#{escape(articles.first.url)}</dc:source>) : ""}
            <meta property="dcterms:modified">#{Time.current.utc.strftime("%Y-%m-%dT%H:%M:%SZ")}</meta>
          </metadata>
          <manifest>
            <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
            <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
            <item id="style" href="style.css" media-type="text/css"/>
            #{items.join("\n    ")}
          </manifest>
          <spine toc="ncx">
            #{spine.join("\n    ")}
          </spine>
        </package>
      XML
    end

    def nav_xhtml(chapters)
      links = chapters.each_with_index.map { |(name, _), index| %(<li><a href="#{name}">#{escape(articles[index].display_title)}</a></li>) }
      <<~XML
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE html>
        <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
        <head><title>#{escape(title)}</title><link rel="stylesheet" href="style.css"/></head>
        <body>
          <nav epub:type="toc" id="toc">
            <h1>Contents</h1>
            <ol>
              #{links.join("\n      ")}
            </ol>
          </nav>
        </body>
        </html>
      XML
    end

    def toc_ncx(chapters)
      points = chapters.each_with_index.map do |(name, _), index|
        %(<navPoint id="np-#{index + 1}" playOrder="#{index + 1}"><navLabel><text>#{escape(articles[index].display_title)}</text></navLabel><content src="#{name}"/></navPoint>)
      end
      <<~XML
        <?xml version="1.0" encoding="UTF-8"?>
        <ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
          <head><meta name="dtb:uid" content="#{identifier}"/><meta name="dtb:depth" content="1"/></head>
          <docTitle><text>#{escape(title)}</text></docTitle>
          <navMap>
            #{points.join("\n    ")}
          </navMap>
        </ncx>
      XML
    end

    def chapter_xhtml(article, index)
      byline = [ article.author, article.site_name.presence || article.domain, article.published_at&.to_date&.then { |date| I18n.l(date, format: :long) } ].compact_blank
      <<~XML
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE html>
        <html xmlns="http://www.w3.org/1999/xhtml">
        <head><title>#{escape(article.display_title)}</title><link rel="stylesheet" href="style.css"/></head>
        <body>
          <section id="article-#{article.id}">
            <h1>#{escape(article.display_title)}</h1>
            <p class="byline">#{escape(byline.join(" · "))}#{" · " if byline.any?}<a href="#{escape(article.url)}">#{escape(article.domain.to_s)}</a></p>
            #{body_xhtml(article, index)}
          </section>
        </body>
        </html>
      XML
    end

    # The sanitized article HTML as XHTML, with archived images embedded and
    # images we do not have (or cannot convert) removed rather than broken.
    def body_xhtml(article, index)
      return "<p><em>This article has not been extracted yet.</em></p>" if article.content_html.blank?
      fragment = Nokogiri::HTML5.fragment(article.content_html)
      blobs = article_blobs(article)
      fragment.css("picture").each { |picture| picture.at_css("img") ? picture.replace(picture.at_css("img")) : picture.remove }
      fragment.css("img").each do |img|
        blob = blobs[Article::Archive.blob_id_in(img["src"])]
        path = blob && embed_image(blob, index)
        if path
          img["src"] = path
          img.remove_attribute("srcset")
          img.remove_attribute("loading")
          img["alt"] ||= ""
        elsif (figure = img.ancestors("figure").first)
          figure.remove
        else
          img.remove
        end
      end
      fragment.css("video, audio, iframe, source, script, noscript").each(&:remove)
      fragment.to_xhtml(encoding: "UTF-8")
    end

    def article_blobs(article)
      article.images.map(&:blob).index_by(&:id)
    end

    # Kindles read JPEG, PNG and GIF; anything else is converted to JPEG.
    def embed_image(blob, index)
      key = "images/#{index}-#{blob.key}"
      return @embedded[key] if (@embedded ||= {}).key?(key)
      bytes = blob.download
      type = blob.content_type.to_s
      unless %w[image/jpeg image/png image/gif].include?(type)
        bytes = Vips::Image.new_from_buffer(bytes, "").write_to_buffer(".jpg[Q=85]")
        type = "image/jpeg"
      end
      path = "#{key}.#{type.split("/").last}"
      @images[path] = [ bytes, type ]
      @embedded[key] = path
    rescue => error
      Rails.logger.info "EPUB: skipping image #{blob.key}: #{error.message}"
      @embedded[key] = nil
    end

    def escape(text)
      CGI.escapeHTML(text.to_s)
    end
end
