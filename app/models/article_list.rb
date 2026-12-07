# One of the lists in the sidebar: Home (unread), Liked, Archive, Couldn't
# save (failed, archived or not), a folder or a tag, in a sort order. Knows its title and count for the header.
class ArticleList
  attr_reader :user, :state, :sort, :folder, :tag

  def initialize(user, state: "unread", sort: "newest", folder: nil, tag: nil)
    @user = user
    @state = state
    @sort = sort
    @folder = folder
    @tag = tag
  end

  def articles
    scope = user.articles
    scope = if folder
      scope.in_folder(folder)
    elsif tag
      scope.tagged(tag)
    else
      case state
      when "liked" then scope.liked
      when "archived" then scope.archived
      when "failed" then scope.failed
      else scope.unread
      end
    end
    scope.sorted(sort)
  end

  def failed?
    state == "failed" && !folder && !tag
  end

  def home?
    state == "unread" && !folder && !tag
  end

  def title
    return folder.name if folder
    return "##{tag}" if tag
    { "liked" => "Liked", "archived" => "Archive", "failed" => "Couldn't save" }.fetch(state, "Home")
  end

  def icon
    return "folder" if folder
    return "tag" if tag
    { "liked" => "heart", "archived" => "archive", "failed" => "warning" }.fetch(state, "home")
  end

  def empty_message
    return "No articles in this folder." if folder
    return "No articles tagged ##{tag}." if tag
    { "liked" => "Articles you like show up here.", "archived" => "Articles you archive show up here.", "failed" => "Every article saved fine." }.fetch(state, "Nothing to read yet. Paste a link with ⌘K, or save one from your browser.")
  end

  def count
    articles.count
  end

  def path(helpers, **params)
    return helpers.folder_path(folder, **params) if folder
    return helpers.tag_path(tag, **params) if tag
    case state
    when "liked" then helpers.liked_path(**params)
    when "archived" then helpers.archive_path(**params)
    when "failed" then helpers.failed_path(**params)
    else helpers.root_path(**params)
    end
  end
end
