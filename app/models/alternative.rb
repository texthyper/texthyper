# An app people leave for Texthyper, with the page that helps them switch
# (/alternatives/<slug>). The pages are written in config/alternatives.yml.
class Alternative
  Row = Data.define(:feature, :theirs, :ours)

  REIMPORT = "Pages you already saved in Texthyper are skipped, and their highlights merged in, so importing twice is safe."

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

  def carries_over_question
    "What carries over from #{name}?"
  end

  def move_question
    "How do I move my library from #{name}?"
  end

  def better_question
    "Where is #{name} better than Texthyper?"
  end

  # The page's questions and answers as schema.org FAQPage, worded as the
  # headings and text people see on it.
  def faq
    questions = {
      carries_over_question => [ *what_carries_over.map { "#{it}." }, REIMPORT ],
      move_question => [ *export_steps.map { Nokogiri::HTML5.fragment(it).text }, after_import ],
      better_question => better_at
    }.reject { |_question, answer| answer.empty? }

    {
      "@context": "https://schema.org",
      "@type": "FAQPage",
      mainEntity: questions.map do |question, answer|
        { "@type": "Question", name: question, acceptedAnswer: { "@type": "Answer", text: answer.join(" ") } }
      end
    }
  end
end
