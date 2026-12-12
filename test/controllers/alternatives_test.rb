require "test_helper"

# The "switch from" pages and the sitemap, on the apex.
class AlternativesTest < ActionDispatch::IntegrationTest
  setup { host! "localhost" }

  test "each app has its own page, with its own title, description and share image" do
    Alternative.all.each do |alternative|
      get alternative_path(alternative)
      assert_response :success
      assert_select "title", text: "#{alternative.title} · Texthyper"
      assert_select "meta[name=description][content=?]", alternative.description
      assert_select "meta[property='og:image'][content$='/og-image-switch.png']"
      assert_select "h1", text: alternative.headline
      assert_select "h2", text: "What carries over from #{alternative.name}?"
      assert_select "nav[aria-label='Other apps'] a", count: Alternative.all.size - 1
    end
  end

  test "each page's questions are marked up as a FAQPage, worded as on the page" do
    get alternative_path("pocket")
    faq = JSON.parse(css_select("script[type='application/ld+json']").first.text)
    assert_equal "FAQPage", faq["@type"]
    questions = faq["mainEntity"].map { it["name"] }
    assert_equal [ "What carries over from Pocket?", "How do I move my library from Pocket?", "Where is Pocket better than Texthyper?" ], questions
    questions.each { |question| assert_select "h2", text: question }
    assert_match "upload the file as is", faq["mainEntity"].second["acceptedAnswer"]["text"]
    assert_no_match(/<code>|&amp;/, faq["mainEntity"].second["acceptedAnswer"]["text"])
    assert_match "Pocket's settings", faq["mainEntity"].second["acceptedAnswer"]["text"]
  end

  test "a page for an app still running compares prices with a checked-on date" do
    get alternative_path("instapaper")
    assert_select "th", text: "Instapaper"
    assert_select "td", text: /\$59.99 a year/
    assert_select "p", text: /checked on December 4, 2026/
    assert_select "h2", text: "Where is Instapaper better than Texthyper?"
    assert_select "li", text: /first 1,000 accounts keep everything/

    Rails.configuration.texthyper.stub(:founding_limit, User.founding.count) do
      get alternative_path("instapaper")
      assert_select "li", text: /first .* accounts/, count: 0
    end

    get alternative_path("pocket")
    assert_select "table", count: 0
    assert_select "p", text: /Pocket closed on July 8, 2025/
  end

  test "the index lists every page and the site links to it" do
    get alternatives_path
    assert_response :success
    Alternative.all.each { |alternative| assert_select "a[href=?]", alternative_path(alternative) }
    assert_select "footer a[href='/alternatives']", text: "Switch to Texthyper"

    get "/"
    assert_select "#import a[href='/alternatives/readwise-reader']", text: "Readwise Reader"
    assert_select "#import a[href='/alternatives/wallabag']", count: 0
  end

  test "an unknown app is not found" do
    get "/alternatives/nope"
    assert_response :not_found
  end

  test "the sitemap lists the public pages" do
    get "/sitemap.xml"
    assert_response :success
    assert_equal "application/xml", response.media_type
    locations = Nokogiri::XML(response.body).remove_namespaces!.xpath("//loc").map(&:text)
    assert_includes locations, "http://localhost/"
    assert_includes locations, "http://localhost/alternatives/pocket"
    assert_includes locations, "http://localhost/help"
  end
end
