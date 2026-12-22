class ApplicationController < ActionController::Base
  include Authentication
  # Cloudflare Turnstile on the forms a stranger can post (verify_human gem):
  # `verify_human "name"` in a controller, `human_verification_tag` in its form.
  include HumanVerification

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern, unless: :link_preview?

  helper_method :current_user

  private
    # iMessage fetches link previews as Safari 9, which allow_browser would
    # turn away; its user agent carries Facebook's crawler name.
    def link_preview?
      request.user_agent.to_s.include?("facebookexternalhit")
    end

    # What the rate limiters count by: the address for IPv4, the /64 for
    # IPv6, where one person's devices tend to share a prefix and rotating
    # the last 64 bits costs nothing.
    def rate_limit_key
      ip = IPAddr.new(request.remote_ip)
      ip = ip.native if ip.ipv4_mapped?
      ip.ipv6? ? ip.mask(64).to_s : ip.to_s
    rescue IPAddr::Error
      request.remote_ip
    end

    def send_epub(epub)
      send_data epub.to_s, type: "application/epub+zip", filename: epub.filename, disposition: "attachment"
    end

    def current_user
      Current.user
    end

    # A list page is HTML unless "Load more" asked for the next page as a
    # Turbo Stream by extension. The Accept header alone cannot decide: a
    # redirect after a Turbo form submission carries the stream type too.
    def render_list
      render "articles/index", formats: params[:format] == "turbo_stream" ? :turbo_stream : :html
    end

    # The page a folder or tag was changed from, by its menu in the sidebar.
    def return_path
      url_from(params[:return_to])
    end

    # Sidebar counts and lists, needed by every page with the app shell.
    def load_sidebar
      @sidebar_counts = {
        unread: current_user.articles.unread.count,
        liked: current_user.articles.liked.count,
        archived: current_user.articles.archived.count,
        failed: current_user.articles.failed.count,
        notes: current_user.highlights.count
      }
      @sidebar_folders = current_user.folders.left_joins(:articles).group("folders.id").select("folders.*, COUNT(articles.id) AS articles_count")
      @sidebar_tags = current_user.tags.left_joins(:articles).group("tags.id").select("tags.*, COUNT(articles.id) AS articles_count")
    end
end
