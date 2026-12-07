# What every Texthyper MCP tool shares: the signed-in user (the token's,
# through Current), errors returned to the model as tool errors it can act
# on, and the compact JSON for articles and highlights.
class McpServer::Tool < MCP::Tool
  # ChatGPT's tool scan reads how each tool is signed in to from the tool
  # itself, not only from the server's OAuth metadata.
  SECURITY_SCHEMES = [ { type: "oauth2", scopes: [ "mcp" ] } ].freeze

  ARTICLE_SCHEMA = {
    type: "object",
    properties: {
      id: { type: "integer" },
      title: { type: "string" },
      url: { type: "string" },
      app_url: { type: "string", description: "Opens the article in Texthyper" },
      author: { type: "string" },
      site_name: { type: "string" },
      excerpt: { type: "string" },
      status: { type: "string", description: "pending while the text is extracted, then ready or failed" },
      error_message: { type: "string" },
      reading_time_minutes: { type: "integer" },
      liked: { type: "boolean" },
      archived: { type: "boolean" },
      folder: { type: "string" },
      tags: { type: "array", items: { type: "string" } },
      highlights_count: { type: "integer" },
      read_fraction: { type: "number", description: "How far the user has read, from 0 to 1" },
      saved_at: { type: "string" },
      published_at: { type: "string" }
    },
    required: %w[ id title url app_url status liked archived tags highlights_count read_fraction saved_at ]
  }.freeze

  HIGHLIGHT_SCHEMA = {
    type: "object",
    properties: {
      id: { type: "integer" },
      article_id: { type: "integer" },
      text: { type: "string" },
      comment: { type: "string" },
      color: { type: "string" },
      created_at: { type: "string" },
      article_title: { type: "string" }
    },
    required: %w[ id article_id text color created_at ]
  }.freeze

  NEXT_CURSOR_SCHEMA = { type: %w[ string null ], description: "Pass as cursor for the next page; null on the last one" }.freeze

  def self.inherited(subclass)
    super
    subclass.meta(securitySchemes: SECURITY_SCHEMES)
  end

  # Claude's directory reads a tool's display name from its annotations,
  # other clients from the tool itself, so the title goes in both.
  def self.annotations(hash = nil)
    hash ? super(hash.merge(title: title_value)) : super()
  end

  def self.article_schema(**extra)
    ARTICLE_SCHEMA.merge(properties: ARTICLE_SCHEMA[:properties].merge(extra))
  end

  def self.call(server_context:, **arguments)
    new(server_context).call(**arguments)
  end

  def initialize(server_context)
    @server_context = server_context
  end

  def call(**arguments)
    payload = perform(**arguments).as_json
    # structured_content is the machine-readable channel; the text block
    # mirrors it for clients that only read content.
    MCP::Tool::Response.new([ { type: "text", text: JSON.generate(payload) } ], structured_content: payload)
  rescue ActiveRecord::RecordNotFound => error
    error_response "No #{error.model.to_s.underscore.humanize(capitalize: false)} with id #{error.id} in this library."
  rescue ActiveRecord::RecordInvalid => error
    error_response error.record.errors.full_messages.to_sentence
  rescue McpServer::Error => error
    error_response error.message
  end

  private
    def user
      Current.user
    end

    def host
      @server_context[:host]
    end

    def find_folder(name)
      user.folders.find_by("lower(name) = ?", name.to_s.strip.downcase) ||
        raise(McpServer::Error, "No folder named #{name.inspect}. Folders: #{user.folders.order(:position).pluck(:name).join(", ").presence || "none yet"}.")
    end

    def article_json(article)
      {
        id: article.id,
        title: article.display_title,
        url: article.url,
        app_url: "#{host}/articles/#{article.id}",
        author: article.author.presence,
        site_name: article.site_name.presence || article.domain,
        excerpt: article.excerpt.presence,
        status: article.status,
        error_message: article.error_message,
        reading_time_minutes: (article.reading_time if article.ready?),
        liked: article.liked,
        archived: article.archived,
        folder: article.folder&.name,
        tags: article.tag_names,
        highlights_count: article.highlights_count,
        read_fraction: article.progress_fraction.round(2),
        saved_at: article.saved_at,
        published_at: article.published_at
      }.compact
    end

    def highlight_json(highlight)
      {
        id: highlight.id,
        article_id: highlight.article_id,
        text: highlight.text,
        comment: highlight.comment,
        color: highlight.color,
        created_at: highlight.created_at
      }.compact
    end

    def error_response(message)
      MCP::Tool::Response.new([ { type: "text", text: message } ], error: true)
    end
end
