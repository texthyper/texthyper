# A reader telling us an article came out wrong. Each report is filed in
# Linear: one issue per domain while it's open, each later report a
# comment on it, so a site that breaks for many readers is one issue.
class Article::Report < ApplicationRecord
  PROBLEMS = {
    "formatting" => "Formatting looks wrong",
    "images" => "Images are missing or broken",
    "missing_text" => "Text is missing or cut off",
    "wrong_page" => "Not the article (paywall, login or cookie notice)",
    "other" => "Something else"
  }.freeze
  PLATFORMS = %w[ web ios android extension api ].freeze

  belongs_to :article

  validates :problem, inclusion: { in: PROBLEMS.keys }
  validates :platform, inclusion: { in: PLATFORMS }
  validates :comment, length: { maximum: 2000 }
  validates :app_version, length: { maximum: 50 }
  validate { errors.add(:base, "Tell us what's wrong") if problem == "other" && comment.blank? }

  before_create :snapshot_article
  after_create_commit :file_later

  def file_later
    ArticleReportFilingJob.perform_later(self)
  end

  def file
    return unless Linear.configured?

    if (issue = open_issue)
      Linear.create_comment(issue_id: issue.id, body: summary)
    else
      issue = Linear.create_issue(title: "Fix reported problems with articles from #{domain || article.url}", description: description)
    end
    update!(linear_issue_id: issue.id, linear_issue_url: issue.url)
  end

  private
    def snapshot_article
      self.domain = article.domain
      self.content_version = article.content_version
    end

    def open_issue
      previous = Article::Report.where(domain: domain).where.not(id: id).where.not(linear_issue_id: nil).order(:id).last
      Linear::Issue.new(id: previous.linear_issue_id, url: previous.linear_issue_url) if previous && Linear.open_issue?(previous.linear_issue_id)
    end

    def description
      <<~MARKDOWN
        Readers reported problems with articles from #{domain || "this site"}. The first report is below; later ones are added as comments while this issue is open.

        Reports are unverified: save the article locally and check its extraction before changing anything.

        #{summary}
      MARKDOWN
    end

    def summary
      lines = [ "**#{PROBLEMS[problem]}** · #{platform_label} · #{created_at.to_date.to_fs(:long)}", "" ]
      lines.push(comment.strip.gsub(/^/, "> "), "") if comment.present?
      lines.push(
        "- Article: [#{article.display_title.gsub(/[\[\]]/, "")}](#{article.url})",
        "- Saved: #{article.original_source == "client" ? "as the browser or app rendered it" : "fetched by the server"}",
        "- Status: #{article.status}, #{article.word_count} words#{", content version `#{content_version.first(12)}`" if content_version}",
        "- Lookup: article #{article.id}, report #{id}"
      )
      lines.join("\n")
    end

    def platform_label
      [ platform == "ios" ? "iOS" : platform.capitalize, app_version ].compact_blank.join(" ")
    end
end
