# A curated list of articles anyone can add to their library in one click
# (/@<curator's X username>/shelves/<slug>), credited to whoever put it together. The shelves are
# written in config/shelves.yml, which also says how to make one.
class Shelf
  Curator = Data.define(:name, :handle, :source_url) do
    def profile_url = "https://x.com/#{handle}"
    def avatar = "shelves/curators/#{handle}.jpg"
  end

  Item = Data.define(:title, :author, :url, :cover, :words) do
    def slug = title.parameterize
  end

  attr_reader :slug, :title, :description, :curator, :items

  def self.all
    @all ||= YAML.load_file(Rails.root.join("config/shelves.yml"))
      .map { |slug, attributes| new(slug:, **attributes.symbolize_keys) }
  end

  # Every reader who adds a shelf saves the same pages, so its sites are asked
  # for each page once a day rather than once a reader.
  def self.cache_page(url, &)
    if all.any? { |shelf| shelf.items.any? { |item| item.url == url } }
      Rails.cache.fetch([ "shelf_page", url ], expires_in: 1.day, &)
    else
      yield
    end
  end

  def self.forget_page(url)
    Rails.cache.delete([ "shelf_page", url ])
  end

  def self.find(username, slug)
    all.find { |shelf| shelf.username == username && shelf.slug == slug } or raise ActiveRecord::RecordNotFound
  end

  def initialize(slug:, title:, description:, curator:, items:)
    @slug, @title, @description = slug, title, description
    @curator = Curator.new(**curator.symbolize_keys)
    @items = items.map { |item| Item.new(**item.symbolize_keys) }
  end

  def to_param = slug

  def username = curator.handle

  def cover_path(item) = "shelves/#{slug}/#{item.slug}.webp"

  def find_item(slug)
    items.find { |item| item.slug == slug } or raise ActiveRecord::RecordNotFound
  end

  # Returns the articles the reader didn't have yet. Last one first, so Home,
  # newest first, shows them in the shelf's order. A whole shelf takes the
  # pace of an import, so a popular one doesn't hold up everyone's saves.
  def add_to(user, items: self.items)
    items.reverse.map { |item| save(item, user, pace: items.many? ? :bulk : :save) }.select(&:previously_new_record?)
  end

  def items_saved_by(user)
    saved = user ? user.articles.where(url: items.map(&:url)).pluck(:url) : []
    items.select { |item| item.url.in?(saved) }
  end

  private
    def save(item, user, pace:)
      Article.save_url(user, url: item.url, title: item.title, via: "shelf", via_app: slug, pace:)
    rescue ActiveRecord::RecordNotUnique # Added by another request just now.
      user.articles.find_by!(url: item.url)
    end
end
