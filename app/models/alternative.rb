# An app people leave for Texthyper, with the page that helps them switch
# (/alternatives/<slug>). The pages are written in config/alternatives.yml.
class Alternative
  Row = Data.define(:feature, :theirs, :ours)

  attr_reader :slug, :name, :title, :description, :headline, :intro, :shut_down,
    :what_carries_over, :export_steps, :after_import, :comparison, :better_at, :checked_on

  def self.all
    @all ||= YAML.load_file(Rails.root.join("config/alternatives.yml"), permitted_classes: [ Date ])
      .map { |slug, attributes| new(slug:, **attributes.symbolize_keys) }
  end

  def self.find_by(slug:)
    all.find { |alternative| alternative.slug == slug }
  end

  def self.find(slug)
    find_by(slug:) or raise ActiveRecord::RecordNotFound
  end

  def initialize(slug:, comparison: [], better_at: [], shut_down: nil, checked_on: nil, **attributes)
    @slug, @shut_down, @better_at, @checked_on = slug, shut_down, better_at, checked_on
    @comparison = comparison.map { |row| Row.new(*row) }
    attributes.each { |name, value| instance_variable_set("@#{name}", value) }
  end

  def shut_down?
    shut_down.present?
  end

  def to_param
    slug
  end
end
