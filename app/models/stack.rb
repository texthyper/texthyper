# A curated list of articles anyone can add to their library in one click
# (/@<curator's X username>/stacks/<slug>), credited to whoever put it
# together. The stacks are written in config/stacks.yml, which also says how
# to make one.
class Stack
  Curator = Data.define(:name, :handle, :source_url) do
    def profile_url = "https://x.com/#{handle}"
    def avatar = "stacks/curators/#{handle}.jpg"
  end

  # A book in the pile, in the look of its site (config/stack_sites.yml).
  Item = Data.define(:title, :author, :url, :site, :words) do
    def slug = title.parameterize
    def look = SITES.fetch(site)

    # In pixels, by reading time, but less steeply, or a three-hour read would
    # be a page tall. A long title can still make a book on a phone thicker.
    def thickness
      (22 + Math.sqrt((words / Article::WORDS_PER_MINUTE.to_f).ceil) * 14.5).round
    end
  end

  SITES = YAML.load_file(Rails.root.join("config/stack_sites.yml"))
  TITLE_IMAGE_SCALE = 3

  attr_reader :slug, :title, :folder, :description, :curator, :items

  def self.all
    @all ||= YAML.load_file(Rails.root.join("config/stacks.yml"))
      .map { |slug, attributes| new(slug:, **attributes.symbolize_keys) }
  end

  # Every reader who adds a stack saves the same pages, so its sites are asked
  # for each page once a day rather than once a reader.
  def self.cache_page(url, &)
    if all.any? { |stack| stack.items.any? { |item| item.url == url } }
      Rails.cache.fetch([ "stack_page", url ], expires_in: 1.day, &)
    else
      yield
    end
  end

  def self.forget_page(url)
    Rails.cache.delete([ "stack_page", url ])
  end

  def self.find(username, slug)
    all.find { |stack| stack.username == username && stack.slug == slug } or raise ActiveRecord::RecordNotFound
  end

  def initialize(slug:, title:, folder:, description:, curator:, items:)
    @slug, @title, @folder, @description = slug, title, folder, description
    @curator = Curator.new(**curator.symbolize_keys)
    @items = items.map { |item| Item.new(**item.symbolize_keys) }
  end

  def to_param = slug

  def username = curator.handle

  def title_image(item, wide: false) = "stacks/#{slug}/#{item.slug}#{"-wide" if wide}.png"

  # Width and height on the page, from the file's PNG header.
  def title_image_size(item, wide: false)
    @title_image_sizes ||= {}
    @title_image_sizes[[ item, wide ]] ||=
      Rails.root.join("app/assets/images", title_image(item, wide:)).binread(8, 16).unpack("N2").map { it / TITLE_IMAGE_SCALE }
  end

  # How far a book sticks in from the pile's left and right edge, from 0 to 1:
  # uneven, but the same every time.
  def insets(item)
    position = items.index(item) + 1
    [ 1, 2 ].map { |seed| ((position * 7919 + seed * 104729) % 97 / 96.0).round(2) }
  end

  def find_item(slug)
    items.find { |item| item.slug == slug } or raise ActiveRecord::RecordNotFound
  end

  # Returns the articles the reader didn't have yet. Last one first, so Home,
  # newest first, shows them in the stack's order. A whole stack takes the
  # pace of an import, so a popular one doesn't hold up everyone's saves, and
  # goes in a folder of its own, so it doesn't bury what the reader had. The
  # articles they already had stay where they filed them.
  def add_to(user, items: self.items)
    added = items.reverse.map { |item| save(item, user, pace: items.many? ? :bulk : :save) }.select(&:previously_new_record?)
    if items == self.items && added.any?
      folder = folder_of(user) || user.folders.create!(name: self.folder)
      added.each { |article| article.update!(folder:) }
    end
    added
  end

  def folder_of(user)
    user&.folders&.find_by(name: folder)
  end

  def items_saved_by(user)
    saved = user ? user.articles.where(url: items.map(&:url)).pluck(:url) : []
    items.select { |item| item.url.in?(saved) }
  end

  private
    def save(item, user, pace:)
      Article.save_url(user, url: item.url, title: item.title, via: "stack", via_app: slug, pace:)
    rescue ActiveRecord::RecordNotUnique # Added by another request just now.
      user.articles.find_by!(url: item.url)
    end
end
