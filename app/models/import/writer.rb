# Turns parsed entries into articles and highlights for the import's user,
# and fills in the import's counts and report (unmatched titles, rows that
# failed validation, how many failed pages got their text from the file).
class Import::Writer
  MATCH_MIN_LENGTH = 20

  attr_reader :import, :user

  def initialize(import)
    @import = import
    @user = import.user
    @folders = {}
    @titles = nil
    @created = @skipped = @highlights = 0
    @report = { "unmatched" => [], "errors" => [], "restored" => 0 }
  end

  def write(entries)
    entries.each { |entry| write_entry(entry) }
    import.update!(articles_count: @created, skipped_count: @skipped, highlights_count: @highlights, report: @report)
  end

  private
    def write_entry(entry)
      if entry.url.present?
        article = find_or_create(entry)
        add_highlights(article, entry.highlights) if article
      else
        write_title_only(entry)
      end
    end

    def find_or_create(entry)
      url = Article.normalize_url(entry.url)
      if (existing = user.articles.find_by(url: url))
        return claim_starter(existing, entry) if existing.starter?
        restore_text(existing, entry)
        @skipped += 1
        return existing
      end

      article = user.articles.new(
        url: url, title: entry.title.to_s.truncate(500), author: entry.author, excerpt: entry.excerpt,
        published_at: entry.published_at, **state_of(entry)
      )
      if entry.content_html.present?
        article.original_html = wrap_document(entry)
        article.original_source = "import"
      end
      unless article.save
        @report["errors"] << { "url" => entry.url.to_s.truncate(200), "message" => article.errors.full_messages.to_sentence } if @report["errors"].size < 50
        @skipped += 1
        return nil
      end
      article.tag_names = entry.tags if entry.tags.any?
      article.extract_later(pace: :bulk)
      @created += 1
      article
    end

    def state_of(entry)
      saved_at = entry.saved_at || Time.current
      {
        saved_at: saved_at, saved_via: "import", folder: folder_named(entry.folder),
        archived: entry.archived, archived_at: (saved_at if entry.archived),
        liked: entry.liked, liked_at: (saved_at if entry.liked),
        progress_fraction: (entry.progress.to_f.clamp(0.0, 1.0) if entry.progress)
      }.compact
    end

    # A starter article the account came with is theirs once they bring it
    # along: it keeps its text and takes everything else from the file.
    def claim_starter(article, entry)
      article.update!(state_of(entry))
      article.tag_names = entry.tags if entry.tags.any?
      @created += 1
      article
    end

    # A page that couldn't be fetched (gone, blocked) gets the text the file
    # carries for it.
    def restore_text(article, entry)
      return unless article.failed? && entry.content_html.present?
      article.update!(original_html: wrap_document(entry), original_source: "import")
      article.retry_extraction(pace: :bulk)
      @report["restored"] += 1
    end

    # Kindle and Readwise highlight files: each passage goes to the article
    # with that title, else to the one whose text contains it.
    def write_title_only(entry)
      by_title = article_titled(entry.title)
      entry.highlights.each do |highlight|
        article = by_title || article_containing(highlight.text)
        if article
          add_highlights(article, [ highlight ])
        else
          @report["unmatched"] << { "title" => entry.title.to_s.truncate(200), "text" => highlight.text.truncate(200) } if @report["unmatched"].size < 100
        end
      end
    end

    def add_highlights(article, highlights)
      return if highlights.empty?
      existing = article.highlights.pluck(:quote).map { |quote| squash(quote["exact"]) }
      highlights.each do |highlight|
        next if highlight.text.blank? || existing.include?(squash(highlight.text))
        selectors = selectors_for(article, highlight)
        record = article.highlights.new(
          quote: selectors[:quote], position: selectors[:position], content_version: selectors[:content_version],
          color: highlight.color, comment: highlight.note
        )
        record.created_at = highlight.created_at if highlight.created_at
        if record.save
          existing << squash(highlight.text)
          @highlights += 1
        end
      end
    end

    def selectors_for(article, highlight)
      if highlight.quote.is_a?(Hash) && highlight.position.is_a?(Hash) && highlight.position["start"]
        return { quote: highlight.quote, position: highlight.position, content_version: nil }
      end
      if article.ready? && (located = article.locate(highlight.text))
        return { quote: located[:quote], position: located[:position], content_version: article.content_version }
      end
      { quote: { "exact" => highlight.text }, position: {}, content_version: nil }
    end

    def article_titled(title)
      return nil if title.blank?
      @titles ||= user.articles.pluck(:id, :title).to_h { |id, name| [ squash(name), id ] }
      id = @titles[squash(title)] || @titles[squash(title.sub(/\s*\([^)]*\)\s*\z/, ""))]
      id && user.articles.find(id)
    end

    def article_containing(text)
      return nil if text.length < MATCH_MIN_LENGTH
      probe = text.gsub(/\s+/, " ")[0, 120]
      user.articles.where("content_text ILIKE ?", "%#{Article.sanitize_sql_like(probe)}%").order(saved_at: :desc).first
    end

    def folder_named(name)
      return nil if name.blank?
      key = name.to_s.strip.truncate(100)
      @folders[key.downcase] ||= user.folders.where("lower(name) = ?", key.downcase).first || user.folders.create!(name: key)
    end

    def wrap_document(entry)
      "<!doctype html><html><head><meta charset=\"utf-8\"><title>#{ERB::Util.html_escape(entry.title.to_s)}</title></head><body><article>#{entry.content_html}</article></body></html>"
    end

    def squash(text)
      text.to_s.downcase.gsub(/[^\p{Alnum}]+/, " ").squish
    end
end
