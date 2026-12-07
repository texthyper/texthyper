# Streams a user's library into a zip. See Export for what goes in it.
class Export::Builder
  attr_reader :user, :with_images, :host, :articles_count, :highlights_count

  def initialize(user, with_images: true, host: nil)
    @user = user
    @with_images = with_images
    @host = host.presence || Export::Builder.default_host
    @articles_count = 0
    @highlights_count = 0
  end

  def self.default_host
    configured = ENV["HOST"].presence || Rails.application.config.action_mailer.default_url_options&.dig(:host)
    return "http://localhost:3000" if configured.blank? || configured.start_with?("localhost")
    configured.match?(%r{\Ahttps?://}) ? configured : "https://#{configured}"
  end

  def write_to(path)
    Zip::OutputStream.open(path) do |zip|
      @zip = zip
      write_readme
      write_articles
      write_csv
      write_json
      write_highlights
      write_bookmarks
    end
  end

  private
    def articles
      @articles ||= user.articles.includes(:tags, :folder, :highlights, images_attachments: :blob, lead_image_attachment: :blob, favicon_attachment: :blob).order(:saved_at, :id).to_a
    end

    def entry(name)
      @zip.put_next_entry(name)
      yield @zip
    end

    def write_readme
      entry("README.txt") do |out|
        out.write <<~TEXT
          Texthyper export for #{user.email_address}, #{Time.current.utc.iso8601}

          articles.csv     Every saved page in Pocket's CSV format (title, url, time_added, tags, status).
                           Instapaper, Readwise Reader, Matter, Raindrop and most other apps import this file.
          articles.json    Everything: metadata, folder, tags, reading progress, and highlights with
                           their positions. Texthyper imports it back (Settings → Import).
          highlights.csv   Highlights and notes in the format Readwise imports (Highlight, Title, Author, URL, Note, Location, Date).
          highlights.md    The same, as Markdown grouped by article, for Obsidian and friends.
          bookmarks.html   A Netscape bookmarks file with your folders and tags, for browsers and Raindrop.
          articles/        The extracted article HTML, one standalone file per article#{with_images ? ", with the archived images in images/" : " (images point at the Texthyper server)"}.
        TEXT
      end
    end

    def write_articles
      articles.each do |article|
        @articles_count += 1
        @highlights_count += article.highlights.size
        next if article.content_html.blank?
        html, images = standalone_html(article)
        entry(archive_path(article)) { |out| out.write(html) }
        images.each do |path, blob|
          next if @written_images&.include?(path)
          (@written_images ||= Set.new) << path
          entry(path) { |out| blob.download { |chunk| out.write(chunk) } }
        end
      end
    end

    def write_csv
      entry("articles.csv") do |out|
        out.write CSV.generate_line(%w[title url time_added tags status])
        articles.each do |article|
          out.write CSV.generate_line([ article.display_title, article.url, article.saved_at.to_i, article.tag_names.join("|"), article.archived? ? "archive" : "unread" ])
        end
      end
    end

    def write_json
      entry("articles.json") do |out|
        data = {
          exported_at: Time.current.utc.iso8601,
          folders: user.folders.map { |folder| { id: folder.id, name: folder.name, position: folder.position } },
          articles: articles.map { |article| article_json(article) }
        }
        out.write JSON.pretty_generate(data)
      end
    end

    def article_json(article)
      article.as_json.except(:lead_image_url, :favicon_url, :revision).merge(
        folder: article.folder&.name,
        lead_image_url: article.lead_image_url,
        content_version: article.content_version,
        archive_path: (archive_path(article) if article.content_html.present?),
        highlights: article.highlights.sort_by(&:created_at).map { |highlight| highlight.as_json.except(:revision) }
      )
    end

    def write_highlights
      noted = articles.select { |article| article.highlights.any? }
      entry("highlights.csv") do |out|
        out.write CSV.generate_line(%w[Highlight Title Author URL Note Location Date])
        noted.each do |article|
          article.highlights.sort_by(&:created_at).each do |highlight|
            out.write CSV.generate_line([ highlight.text, article.display_title, article.author, article.url, highlight.comment, highlight.position["start"], highlight.created_at.utc.iso8601 ])
          end
        end
      end
      entry("highlights.md") do |out|
        out.write "# Highlights\n\n"
        noted.each { |article| out.write article.highlights_markdown(article.highlights.sort_by(&:created_at)) + "\n" }
      end
    end

    def write_bookmarks
      entry("bookmarks.html") do |out|
        out.write "<!DOCTYPE NETSCAPE-Bookmark-file-1>\n<META HTTP-EQUIV=\"Content-Type\" CONTENT=\"text/html; charset=UTF-8\">\n<TITLE>Texthyper</TITLE>\n<H1>Texthyper</H1>\n<DL><p>\n"
        groups = articles.group_by { |article| article.archived? ? "Archive" : article.folder&.name || "Home" }
        groups.sort_by { |name, _| [ name == "Home" ? 0 : name == "Archive" ? 2 : 1, name ] }.each do |name, group|
          out.write "    <DT><H3>#{ERB::Util.html_escape(name)}</H3>\n    <DL><p>\n"
          group.each do |article|
            attributes = %(HREF="#{ERB::Util.html_escape(article.url)}" ADD_DATE="#{article.saved_at.to_i}")
            attributes << %( TAGS="#{ERB::Util.html_escape(article.tag_names.join(","))}") if article.tags.any?
            out.write "        <DT><A #{attributes}>#{ERB::Util.html_escape(article.display_title)}</A>\n"
          end
          out.write "    </DL><p>\n"
        end
        out.write "</DL><p>\n"
      end
    end

    def archive_path(article)
      "articles/#{article.id}-#{article.display_title.parameterize.truncate(60, omission: "").presence || "article"}.html"
    end

    # The article as one HTML file, and the image blobs it refers to.
    def standalone_html(article)
      fragment = Nokogiri::HTML5.fragment(article.content_html)
      images = {}
      blobs = article_blobs(article)
      fragment.css("img[src], source[src], a[href]").each do |node|
        attribute = node["src"] ? "src" : "href"
        value = node[attribute].to_s
        next unless value.start_with?("/rails/active_storage/")
        blob = blobs[Article::Archive.blob_id_in(value)]
        if with_images && blob
          path = "images/#{blob.key}-#{blob.filename.sanitized}"
          images[path] = blob
          node[attribute] = "../#{path}"
        else
          node[attribute] = "#{host}#{value}"
        end
      end
      meta = [ article.author, article.site_name.presence || article.domain, article.published_at&.to_date&.iso8601 ].compact
      html = <<~HTML
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>#{ERB::Util.html_escape(article.display_title)}</title>
        #{%(<meta name="author" content="#{ERB::Util.html_escape(article.author)}">) if article.author.present?}
        <link rel="canonical" href="#{ERB::Util.html_escape(article.url)}">
        <style>
          body { max-width: 40rem; margin: 3rem auto; padding: 0 1.25rem; font: 1.0625rem/1.65 Literata, Georgia, serif; color: #1f1d1a; }
          img { max-width: 100%; height: auto; }
          header p { color: #6b665e; font-size: .9rem; }
          pre { overflow: auto; }
          figure { margin: 1.5rem 0; } figcaption { color: #6b665e; font-size: .9rem; }
        </style>
        </head>
        <body>
        <article>
        <header>
        <h1>#{ERB::Util.html_escape(article.display_title)}</h1>
        <p>#{ERB::Util.html_escape(meta.join(" · "))}#{" · " if meta.any?}Saved #{article.saved_at.to_date.iso8601} from <a href="#{ERB::Util.html_escape(article.url)}">#{ERB::Util.html_escape(article.domain.to_s)}</a></p>
        </header>
        #{fragment.to_html}
        </article>
        </body>
        </html>
      HTML
      [ html, images ]
    end

    def article_blobs(article)
      blobs = article.images.map(&:blob)
      blobs << article.lead_image.blob if article.lead_image.attached?
      blobs << article.favicon.blob if article.favicon.attached?
      blobs.index_by(&:id)
    end
end
