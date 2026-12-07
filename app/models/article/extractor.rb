# Runs lib/extractor/extract.mjs (Defuddle with a Readability fallback, see
# docs/extraction.md) on a page's HTML and returns its JSON as a hash with
# string keys: title, author, site_name, published_at, excerpt,
# lead_image_url, content_html, word_count, language, extractor.
module Article::Extractor
  class Error < StandardError; end

  SCRIPT = Rails.root.join("lib/extractor/extract.mjs").to_s
  TIMEOUT = 90

  module_function

  def call(html, url)
    stdout, stderr, status = run_node(html, url)
    raise Error, "Extraction failed: #{stderr.lines.last.to_s.strip.presence || "exit #{status.exitstatus}"}" unless status.success?

    result = JSON.parse(stdout)
    raise Error, "Nothing extractable" if result["content_html"].blank?
    result
  rescue JSON::ParserError
    raise Error, "Extraction returned no result"
  end

  def run_node(html, url)
    Open3.popen3(node_binary, SCRIPT, url) do |stdin, stdout, stderr, wait|
      writer = Thread.new do
        stdin.write(html)
      rescue Errno::EPIPE
        nil
      ensure
        stdin.close
      end
      out = Thread.new { stdout.read }
      err = Thread.new { stderr.read }

      unless wait.join(TIMEOUT)
        Process.kill("KILL", wait.pid) rescue nil
        raise Error, "Extraction timed out"
      end
      writer.join
      [ out.value, err.value, wait.value ]
    end
  rescue Errno::ENOENT
    raise Error, "Node is not installed (needed to extract articles)"
  end

  def node_binary
    ENV.fetch("NODE_BINARY", "node")
  end
end
