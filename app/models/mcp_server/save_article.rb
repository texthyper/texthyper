class McpServer::SaveArticle < McpServer::Tool
  tool_name "save_article"
  title "Save an article"
  description "Save a web page to the user's Texthyper library for reading later. The text is extracted in the background, usually within seconds; read_article works once status is \"ready\". Saving a URL that is already saved returns the existing article. It works like POST /articles in the API: https://texthyper.com/docs/api"
  input_schema(
    properties: {
      url: { type: "string", description: "The page's http(s) URL" },
      title: { type: "string", description: "A title to use until the page's own is extracted" },
      folder: { type: "string", description: "Put it in the folder with this name (it must exist)" },
      tags: { type: "array", items: { type: "string" }, description: "Tags to add to it; tags that don't exist yet are created" }
    },
    required: [ "url" ],
    additionalProperties: false
  )
  output_schema(article_schema(already_saved: { type: "boolean", description: "True when the URL was in the library already" }))
  annotations(read_only_hint: false, idempotent_hint: true, destructive_hint: false, open_world_hint: true)

  def perform(url:, title: nil, folder: nil, tags: [])
    article = Article.save_url(
      user,
      url: url, title: title, folder: (find_folder(folder) if folder.present?),
      via: "mcp", via_app: Current.oauth_application&.name
    )
    raise ActiveRecord::RecordInvalid, article unless article.persisted?
    tags.each { |name| article.add_tag(name) }
    article_json(article).merge(already_saved: !article.previously_new_record?)
  end
end
