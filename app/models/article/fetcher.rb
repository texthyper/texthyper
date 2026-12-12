# Downloads a page or an image with a size cap and timeouts, following
# redirects. Raises Article::Fetcher::Error with a message fit to show.
#
# Only public addresses: every hop's host is resolved, refused if any of its
# addresses is private, loopback, link-local or otherwise internal, and then
# connected to at the address that was checked, so a second DNS answer can't
# swap in an internal one.
module Article::Fetcher
  class Error < StandardError; end

  USER_AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15 Texthyper/1.0"
  PAGE_MAX_BYTES = 10.megabytes
  IMAGE_MAX_BYTES = 5.megabytes
  MAX_REDIRECTS = 5

  INTERNAL_NETWORKS = %w[
    0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12
    192.0.0.0/24 192.168.0.0/16 198.18.0.0/15 224.0.0.0/3
    ::/128 ::1/128 64:ff9b::/96 fc00::/7 fe80::/10 ff00::/8
  ].map { IPAddr.new(it) }.freeze

  Result = Struct.new(:body, :content_type, :charset, keyword_init: true)

  mattr_accessor :resolver, default: ->(host) { Addrinfo.getaddrinfo(host, nil, nil, :STREAM).map(&:ip_address).uniq }
  mattr_accessor :allow_internal_addresses, default: Rails.env.development?

  module_function

  def fetch_page(url, user_agent: USER_AGENT, redirects_left: MAX_REDIRECTS)
    tempfile, content_type = download(url, max_size: PAGE_MAX_BYTES, user_agent: user_agent)
    unless content_type.blank? || content_type.match?(%r{text/html|application/xhtml})
      raise Error, "Not a web page (#{content_type.split(";").first})"
    end
    body = tempfile.read
    charset = content_type[/charset=([\w-]+)/i, 1] || body[/<meta[^>]+charset=["']?([\w-]+)/i, 1] || "UTF-8"
    body = body.force_encoding(charset).encode(Encoding::UTF_8, invalid: :replace, undef: :replace) rescue body.force_encoding(Encoding::UTF_8).scrub

    if (target = refresh_target(body))
      raise Error, "Too many redirects" if redirects_left.zero?
      return fetch_page(URI.join(url, target).to_s, user_agent: user_agent, redirects_left: redirects_left - 1)
    end

    Result.new(body: body, content_type: content_type, charset: charset)
  ensure
    tempfile&.close!
  end

  # A page that is only an immediate <meta http-equiv="refresh">, as Substack
  # serves for open.substack.com links: the article is at the URL it names.
  # A real page that also refreshes is kept: the stub has no text of its own.
  def refresh_target(body)
    return if body.bytesize > 20.kilobytes

    document = Nokogiri::HTML(body)
    content = document.at_xpath("//meta[translate(@http-equiv, 'REFSH', 'refsh')='refresh']/@content").to_s
    delay, target = content.split(";", 2)
    target = target.to_s.strip.sub(/\Aurl\s*=\s*/i, "").delete("'\"")
    document.search("script, style, noscript, title").each(&:remove)
    target if delay.to_i.zero? && target.present? && document.text.squish.empty?
  end

  def fetch_image(url, user_agent: USER_AGENT)
    tempfile, content_type = download(url, max_size: IMAGE_MAX_BYTES, user_agent: user_agent)
    content_type = content_type.split(";").first.to_s
    content_type = Marcel::MimeType.for(tempfile, name: File.basename(URI.parse(url).path.to_s)) unless content_type.start_with?("image/")
    raise Error, "Not an image (#{content_type})" unless content_type.to_s.start_with?("image/")
    tempfile.rewind
    [ tempfile, content_type ]
  rescue Error
    tempfile&.close!
    raise
  end

  def download(url, max_size:, user_agent: USER_AGENT, redirects_left: MAX_REDIRECTS)
    uri = URI.parse(url)
    raise Error, "Could not reach the site (not a web address)" unless uri.is_a?(URI::HTTP) && uri.host.present?

    http = Net::HTTP.new(uri.host, uri.port)
    http.ipaddr = public_address_for(uri.hostname)
    http.use_ssl = uri.scheme == "https"
    http.open_timeout = 10
    http.read_timeout = 20

    http.start do
      http.request(Net::HTTP::Get.new(uri, "User-Agent" => user_agent, "Accept" => "*/*")) do |response|
        case response
        when Net::HTTPRedirection
          raise Error, "Too many redirects" if redirects_left.zero? || response["location"].blank?
          return download(URI.join(uri, response["location"]).to_s, max_size: max_size, user_agent: user_agent, redirects_left: redirects_left - 1)
        when Net::HTTPNotFound
          raise Error, "The page was not found (404)"
        when Net::HTTPSuccess
          return [ read_capped(response, max_size), response["content-type"].to_s ]
        else
          raise Error, "The site answered #{response.code}"
        end
      end
    end
  rescue URI::Error
    raise Error, "Could not reach the site (not a web address)"
  rescue Net::OpenTimeout, Net::ReadTimeout
    raise Error, "The site took too long to answer"
  rescue OpenSSL::SSL::SSLError, SocketError, SystemCallError, IOError, Net::HTTPBadResponse => e
    raise Error, "Could not reach the site (#{e.class.name.demodulize.underscore.humanize.downcase})"
  end

  def read_capped(response, max_size)
    too_large = Error.new("Too large to archive (over #{max_size / 1.megabyte} MB)")
    raise too_large if response.content_length.to_i > max_size

    tempfile = Tempfile.new("texthyper-fetch", binmode: true)
    response.read_body do |chunk|
      raise too_large if tempfile.size + chunk.bytesize > max_size
      tempfile.write(chunk)
    end
    tempfile.rewind
    tempfile
  rescue
    tempfile&.close!
    raise
  end

  def public_address_for(host)
    addresses = ip_literal?(host) ? [ host ] : resolver.call(host)
    raise Error, "Could not reach the site (no address)" if addresses.empty?
    if !allow_internal_addresses && addresses.any? { internal?(it) }
      raise Error, "Could not reach the site (not a public address)"
    end
    addresses.first
  rescue SocketError
    raise Error, "Could not reach the site (no address)"
  end

  def ip_literal?(host)
    IPAddr.new(host)
    true
  rescue IPAddr::InvalidAddressError
    false
  end

  def internal?(address)
    ip = IPAddr.new(address)
    ip = ip.native if ip.ipv4_mapped?
    INTERNAL_NETWORKS.any? { it.include?(ip) }
  rescue IPAddr::InvalidAddressError
    true
  end
end
