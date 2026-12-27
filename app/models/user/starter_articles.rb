# The articles a new account starts with, so there is something to read and
# try highlighting on before the first save: a welcome and two essays in the
# public domain. Their text is in config/starter_articles, never fetched:
# extracting one again (a reader's report, a repair) reads the file again.
# Only what someone saved themselves (Article.saved_by_reader) counts as a
# save, and a starter article they save themselves becomes theirs.
module User::StarterArticles
  extend ActiveSupport::Concern

  DIRECTORY = Rails.root.join("config/starter_articles")

  # In the order Home shows them. Published at noon, so every time zone shows
  # the same day.
  STARTER_ARTICLES = [
    {
      file: "welcome.html", title: "Welcome to Texthyper", site_name: "Texthyper",
      url: "https://texthyper.com/welcome",
      excerpt: "Try out highlighting, make the text comfortable, and see how to save your own articles."
    },
    {
      file: "reading.html", title: "Reading", author: "Henry David Thoreau", site_name: "Walden",
      url: "https://en.wikisource.org/wiki/Walden_(1854)_Thoreau/Reading", published_at: Time.utc(1854, 8, 9, 12)
    },
    {
      file: "self-reliance.html", title: "Self-Reliance", author: "Ralph Waldo Emerson", site_name: "Essays: First Series",
      url: "https://en.wikisource.org/wiki/Essays:_First_Series/Self-Reliance", published_at: Time.utc(1841, 3, 20, 12)
    }
  ].freeze

  # The bundled text for an article that came with the account, also once it
  # was saved by the reader, or nil for a page to fetch.
  def self.content_for(article)
    starter = STARTER_ARTICLES.find { |starter| starter[:url] == article.url } if article.original_source == "starter"
    Article::Sanitizer.sanitize(DIRECTORY.join(starter[:file]).read, base_url: article.url) if starter
  end

  included do
    # In a job: the login endpoints answer as fast for a new address as for
    # one with an account, which is how they keep from telling them apart.
    after_create_commit { StarterArticlesJob.perform_later(self) }
  end

  def add_starter_articles
    transaction do
      STARTER_ARTICLES.each_with_index do |starter, index|
        next if articles.exists?(url: starter[:url])

        article = articles.new(starter.except(:file).merge(saved_via: "starter", original_source: "starter", status: "ready", saved_at: created_at - index.seconds))
        article.set_content User::StarterArticles.content_for(article)
        article.excerpt ||= article.content_text.squish.truncate(400)
        article.save!
      end
    end
  end
end
