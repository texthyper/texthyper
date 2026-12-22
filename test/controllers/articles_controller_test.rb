require "test_helper"

class ArticlesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:marc)
    @article = articles(:emerson)
    sign_in_as @user
  end

  test "home lists unread articles newest first" do
    get root_path
    assert_response :success
    assert_select "h1", text: /Home/
    assert_select "#sidebar a[href='http://localhost/'] .logo-word"
    assert_select "article#article_#{articles(:failed).id} span[title=?]", "The page was not found (404)", text: "Page no longer exists"
    assert_select "article#article_#{@article.id} .row-title", text: @article.title
    assert_select "article#article_#{articles(:archived).id}", count: 0
    assert_select "article#article_#{articles(:others_article).id}", count: 0
    assert_select "span", text: "2 notes"
  end

  test "liked and archive lists" do
    get liked_path
    assert_response :success
    assert_select "article#article_#{articles(:stevenson).id}"
    assert_select "article#article_#{@article.id}", count: 0

    get archive_path
    assert_response :success
    assert_select "article#article_#{articles(:archived).id}"
    assert_select "article#article_#{@article.id}", count: 0
  end

  test "sort sticks in the session" do
    get root_path(sort: "longest")
    assert_response :success
    assert_equal @article.id, css_select("article[data-article-id]").first["data-article-id"].to_i

    get root_path
    assert_equal "longest", session[:sort]
  end

  test "next page as a turbo stream" do
    get root_path(page: 2, format: :turbo_stream)
    assert_response :success
    assert_match "turbo-stream", response.body

    # A Turbo form redirect carries the stream Accept header; still a page.
    get root_path, headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }
    assert_select "h1", text: /Home/
  end

  test "folder and tag lists" do
    get folder_path(folders(:startups))
    assert_response :success
    assert_select "h1", text: /Startups/

    get tag_path("management")
    assert_response :success
    assert_select "h1", text: /#management/

    get folder_path(folders(:others_folder))
    assert_response :not_found
  end

  test "a tag with a slash in its name has a working list" do
    @article.taggings.create!(tag: users(:marc).tags.create!(name: "technology/ai"))

    get root_path
    assert_response :success
    assert_select "a[href='#{tag_path("technology/ai")}']"

    get tag_path("technology/ai")
    assert_response :success
    assert_select "h1", text: /#technology\/ai/

    delete tag_path("technology/ai")
    assert_redirected_to root_path
  end

  test "show puts a YouTube video above its description, ready to play in place" do
    @article.update!(url: "https://youtu.be/3DUXXTvx3iI?si=abc")
    get article_path(@article)
    assert_select "[data-controller=video][data-video-embed-url-value='https://www.youtube-nocookie.com/embed/3DUXXTvx3iI'] button[data-action='video#play'] img[src='https://i.ytimg.com/vi/3DUXXTvx3iI/hqdefault.jpg']"
  end

  test "show has no video for an article" do
    get article_path(@article)
    assert_select "[data-controller=video]", count: 0
  end

  test "show renders the reader with highlights" do
    get article_path(@article)
    assert_response :success
    assert_select ".reader-body p", minimum: 1
    assert_select "[data-reader-content-version-value=?]", @article.content_version
    assert_select "li[data-highlight-id=?]", highlights(:sentiment).id.to_s
  end

  test "the reader goes back, and archives back, to the list it was opened from" do
    get article_path(@article), headers: { "Referer" => "http://#{host}#{liked_path(sort: "oldest")}" }
    assert_select "a[aria-label=Back][href=?]", liked_path(sort: "oldest")
    assert_select "form[action=?] input[name=return_to][value=?]", article_archival_path(@article), liked_path(sort: "oldest")

    get article_path(@article), headers: { "Referer" => "http://#{host}#{article_path(articles(:stevenson))}" }
    assert_select "a[aria-label=Back][href=?]", root_path

    get article_path(@article), headers: { "Referer" => "https://elsewhere.example/liked" }
    assert_select "a[aria-label=Back][href=?]", root_path
  end

  test "archiving from the reader returns to the list with an undo" do
    post article_archival_path(@article), params: { return_to: root_path }
    assert_redirected_to root_path
    assert @article.reload.archived?

    follow_redirect!
    assert_select "#flash", text: /Archived/
    assert_select "#flash form[action=?] input[name=return_to][value=?]", article_archival_path(@article, format: :html), root_path
    assert_select "article#article_#{@article.id}", count: 0

    delete article_archival_path(@article, format: :html), params: { return_to: root_path }
    assert_redirected_to root_path
    assert_not @article.reload.archived?
    follow_redirect!
    assert_select "article#article_#{@article.id}"
  end

  test "unarchiving from the reader stays in the reader" do
    article = articles(:archived)
    delete article_archival_path(article), params: { return_to: archive_path }, as: :turbo_stream
    assert_response :success
    assert_not article.reload.archived?
    assert_match %(turbo-stream action="replace" target="#{ActionView::RecordIdentifier.dom_id(article, :archival)}"), response.body
    assert_match %(name="return_to" value="#{archive_path}"), response.body
  end

  test "liking in the reader leaves its archive button and the list it returns to alone" do
    post article_like_path(@article), as: :turbo_stream
    assert_match %(target="#{ActionView::RecordIdentifier.dom_id(@article, :toolbar)}"), response.body
    assert_no_match %(turbo-stream action="replace" target="#{ActionView::RecordIdentifier.dom_id(@article, :archival)}"), response.body
    assert_no_match %(turbo-stream action="replace" target="#{ActionView::RecordIdentifier.dom_id(@article, :menu)}"), response.body
  end

  test "show as epub and as highlights markdown" do
    get article_path(@article, format: :epub)
    assert_response :success
    assert_equal "application/epub+zip", response.media_type
    assert_match(/attachment; filename="self-reliance/, response.headers["Content-Disposition"])
    assert response.body.start_with?("PK")

    get article_path(@article, format: :md)
    assert_response :success
    assert_includes response.body, "> The sentiment they instil is of more value than any thought they may contain."
  end

  test "bulk epub downloads one digest" do
    post bulk_path, params: { ids: [ @article.id, articles(:stevenson).id, articles(:pending).id ], bulk_action: "epub" }
    assert_response :success
    assert_equal "application/epub+zip", response.media_type
    assert_match(/texthyper-digest/, response.headers["Content-Disposition"])
  end

  test "show for a pending and a failed article" do
    get article_path(articles(:pending))
    assert_response :success
    assert_select "[data-controller=poll]"

    get article_path(articles(:failed))
    assert_response :success
    assert_select "form[action=?] button", article_retry_path(articles(:failed)), text: "Try the Wayback Machine"
  end

  test "cannot see someone else's article" do
    get article_path(articles(:others_article))
    assert_response :not_found
  end

  test "create saves a url and extracts it later" do
    assert_difference -> { @user.articles.count } do
      assert_enqueued_with(job: ArticleExtractionJob) do
        post articles_path, params: { article: { url: "https://example.com/new-post" } }, as: :turbo_stream
      end
    end
    assert_response :success
    assert_equal "web", @user.articles.find_by!(url: "https://example.com/new-post").saved_via
  end

  test "create with a bad url reports the error" do
    post articles_path, params: { article: { url: "nonsense" } }, as: :turbo_stream
    assert_response :unprocessable_entity
    assert_match "add_link_errors", response.body
  end

  test "update edits title and url" do
    patch article_path(@article), params: { article: { title: "Renamed" } }, as: :turbo_stream
    assert_response :success
    assert_equal "Renamed", @article.reload.title
  end

  test "destroy leaves tombstones for the article and its highlights" do
    assert_difference -> { Deletion.count }, 3 do
      delete article_path(@article), as: :turbo_stream
    end
    assert_response :success
    assert_nil Article.find_by(id: @article.id)
  end

  test "deleting from the reader returns to the list it was opened from" do
    delete article_path(@article), params: { return_to: liked_path }, as: :turbo_stream
    assert_redirected_to liked_path
    assert_nil Article.find_by(id: @article.id)
  end

  test "like, archive, move, tag and progress" do
    post article_like_path(@article), as: :turbo_stream
    assert_response :success
    assert @article.reload.liked?
    delete article_like_path(@article), as: :turbo_stream
    assert_not @article.reload.liked?

    post article_archival_path(@article), params: { return_to: root_path }
    assert_redirected_to root_path
    assert @article.reload.archived?

    patch article_move_path(@article), params: { folder_id: folders(:video).id }, as: :turbo_stream
    assert_equal folders(:video), @article.reload.folder
    patch article_move_path(@article), params: { folder_id: folders(:others_folder).id }, as: :turbo_stream
    assert_response :not_found

    post article_tags_path(@article), params: { name: "Design" }, as: :turbo_stream
    assert_includes @article.reload.tag_names, "Design"
    delete article_tag_path(@article, @article.tags.find_by(name: "Design")), as: :turbo_stream
    assert_not_includes @article.reload.tag_names, "Design"

    patch article_progress_path(@article), params: { fraction: 0.8, position: 400 }, as: :json
    assert_response :no_content
    assert_in_delta 0.8, @article.reload.progress_fraction
    assert_equal 400, @article.progress_position
  end

  test "failed lists what couldn't be saved, archived or not" do
    articles(:failed).archive
    get failed_path
    assert_response :success
    assert_select "h1", text: /Couldn't save/
    assert_select "article", 1
    assert_select "article#article_#{articles(:failed).id}"
    assert_select "nav a[href=?]", failed_path
    assert_select "form[action=?] button", bulk_path, text: /Try all again/

    articles(:failed).destroy
    get root_path
    assert_select "nav a[href=?]", failed_path, count: 0
  end

  test "bulk retry of the selection" do
    assert_enqueued_with(job: ArticleExtractionJob, args: [ articles(:failed) ]) do
      post bulk_path, params: { bulk_action: "retry", ids: [ articles(:failed).id ] }
    end
    assert articles(:failed).reload.pending?
  end

  test "bulk retry is paced as bulk work" do
    freeze_time
    100.times { users(:marc).reserve_extraction(:bulk) }
    assert_enqueued_with(job: ArticleExtractionJob, at: 3.seconds.from_now) do
      post bulk_path, params: { bulk_action: "retry", ids: [ articles(:failed).id ] }
    end
  end

  test "bulk actions on every failed article" do
    @article.update!(status: "failed", error_message: "The site answered 403")
    assert_enqueued_jobs 2, only: ArticleExtractionJob do
      post bulk_path, params: { bulk_action: "retry", list: "failed" }
    end
    assert @article.reload.pending?
    assert articles(:failed).reload.pending?

    @article.update!(status: "failed")
    assert_difference -> { users(:marc).articles.count }, -1 do
      post bulk_path, params: { bulk_action: "delete", list: "failed" }
    end
    assert_not Article.exists?(@article.id)
    assert Article.exists?(articles(:stevenson).id)
  end

  test "a blocked article points to the browser extension" do
    articles(:failed).update!(error_message: "The site answered 403, and the Wayback Machine has no copy")
    get article_path(articles(:failed))
    assert_select "p", text: /save it with the\s+browser extension/
    assert_select "form[action=?] button", article_retry_path(articles(:failed)), text: "Try again"
  end

  test "bulk actions" do
    post bulk_path, params: { bulk_action: "archive", ids: [ @article.id, articles(:stevenson).id, articles(:others_article).id ] }
    assert_redirected_to root_path
    assert @article.reload.archived?
    assert articles(:stevenson).reload.archived?
    assert_not articles(:others_article).reload.archived?

    post bulk_path, params: { bulk_action: "tag", name: "batch", ids: [ @article.id ] }
    assert_includes @article.reload.tag_names, "batch"

    post bulk_path, params: { bulk_action: "nope", ids: [ @article.id ] }
    assert_response :bad_request
  end

  test "moving into a folder named on the spot" do
    assert_difference -> { users(:marc).folders.count }, 1 do
      patch article_move_path(@article), params: { folder_name: "  Startup   jobs " }, as: :turbo_stream
    end
    assert_response :see_other
    assert_equal "Startup jobs", @article.reload.folder.name

    assert_no_difference -> { Folder.count } do
      post bulk_path, params: { bulk_action: "move", folder_name: "Startup jobs", ids: [ articles(:stevenson).id ] }
    end
    assert_equal @article.folder, articles(:stevenson).reload.folder
    assert_equal "1 article moved to Startup jobs.", flash[:notice]
  end

  test "retry re-enqueues extraction" do
    assert_enqueued_with(job: ArticleExtractionJob) do
      post article_retry_path(articles(:failed)), as: :turbo_stream
    end
    assert_equal "pending", articles(:failed).reload.status
  end

  test "bookmarklet save" do
    assert_difference -> { @user.articles.count } do
      get save_path(url: "https://example.com/from-bookmarklet", title: "From the bookmarklet")
    end
    assert_equal "bookmarklet", @user.articles.find_by!(url: "https://example.com/from-bookmarklet").saved_via
    assert_redirected_to root_path
  end

  test "requires log in" do
    sign_out
    get liked_path
    assert_redirected_to login_path
  end
end
