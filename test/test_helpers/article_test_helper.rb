module ArticleTestHelper
  PAGE_HTML = <<~HTML
    <!doctype html>
    <html lang="en">
    <head>
      <meta charset="utf-8">
      <title>Walking</title>
      <meta name="author" content="Henry David Thoreau">
      <meta property="og:site_name" content="Standard Ebooks">
      <meta property="og:image" content="https://example.com/images/lead.gif">
      <meta property="article:published_time" content="2023-07-01T00:00:00Z">
    </head>
    <body>
      <nav><a href="/">Home</a> <a href="/essays">Essays</a></nav>
      <article>
        <h1>Walking</h1>
        <p>I wish to speak a word for nature, for absolute freedom and wildness, as contrasted with a freedom and culture merely civil—to regard man as an inhabitant, or a part and parcel of nature, rather than a member of society. I wish to make an extreme statement, if so I may make an emphatic one, for there are enough champions of civilization: the minister and the school-committee, and every one of you will take care of that.</p>
        <p>I have met with but one or two persons in the course of my life who understood the art of Walking, that is, of taking walks—who had a genius, so to speak, for sauntering: which word is beautifully derived “from idle people who roved about the country, in the Middle Ages, and asked charity, under pretence of going à la Sainte Terre” to the Holy Land, till the children exclaimed, “There goes a Sainte-Terrer,” a Saunterer—a Holy-Lander. They who never go to the Holy Land in their walks, as they pretend, are indeed mere idlers and vagabonds; but they who do go there are saunterers in the good sense, such as I mean. Some, however, would derive the word from sans terre, without land or a home, which, therefore, in the good sense, will mean, having no particular home, but equally at home everywhere. For this is the secret of successful sauntering. He who sits still in a house all the time may be the greatest vagrant of all; but the saunterer, in the good sense, is no more vagrant than the meandering river, which is all the while sedulously seeking the shortest course to the sea. But I prefer the first, which, indeed, is the most probable derivation. For every walk is a sort of crusade, preached by some Peter the Hermit in us, to go forth and reconquer this Holy Land from the hands of the Infidels.</p>
        <figure><img src="/images/figure.png" alt="A figure"><figcaption>A figure.</figcaption></figure>
        <p>It is true, we are but fainthearted crusaders, even the walkers, nowadays, who undertake no persevering, never-ending enterprises. Our expeditions are but tours, and come round again at evening to the old hearth-side from which we set out. Half the walk is but retracing our steps. We should go forth on the shortest walk, perchance, in the spirit of undying adventure, never to return—prepared to send back our embalmed hearts only as relics to our desolate kingdoms. If you are ready to leave father and mother, and brother and sister, and wife and child and friends, and never see them again—if you have paid your debts, and made your will, and settled all your affairs, and are a free man, then you are ready for a walk.</p>
        <pre><code>function walk() { return home }</code></pre>
        <p>To come down to my own experience, my companion and I, for I sometimes have a companion, take pleasure in fancying ourselves knights of a new, or rather an old, order—not Equestrians or Chevaliers, not Ritters or Riders, but Walkers, a still more ancient and honorable class, I trust. The chivalric and heroic spirit which once belonged to the Rider seems now to reside in, or perchance to have subsided into, the Walker—not the Knight, but Walker Errant. He is a sort of fourth estate, outside of Church and State and People.</p>
        <p>We have felt that we almost alone hereabouts practised this noble art; though, to tell the truth, at least, if their own assertions are to be received, most of my townsmen would fain walk sometimes, as I do, but they cannot. No wealth can buy the requisite leisure, freedom, and independence, which are the capital in this profession. It comes only by the grace of God. It requires a direct dispensation from Heaven to become a walker. You must be born into the family of the Walkers. Ambulator nascitur, non fit. Some of my townsmen, it is true, can remember and have described to me some walks which they took ten years ago, in which they were so blessed as to lose themselves for half an hour in the woods; but I know very well that they have confined themselves to the highway ever since, whatever pretensions they may make to belong to this select class. No doubt they were elevated for a moment as by the reminiscence of a previous state of existence, when even they were foresters and outlaws.</p>
      </article>
      <footer>Copyright</footer>
    </body>
    </html>
  HTML

  # A 1x1 GIF, enough for Active Storage.
  PIXEL_GIF = Base64.decode64("R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7").freeze

  def stub_page(url, body: PAGE_HTML, status: 200, content_type: "text/html; charset=utf-8")
    stub_request(:get, url).to_return(status: status, body: body, headers: { "Content-Type" => content_type })
  end

  def stub_image(url, content_type: "image/gif")
    stub_request(:get, url).to_return(status: 200, body: PIXEL_GIF, headers: { "Content-Type" => content_type })
  end

  # A post's page as X serves it logged out, reduced to what matters: the
  # login panel the extractors mistake for the article, the post, which
  # links to itself, and a reply. text is the post's text as HTML.
  def x_post_page(text:, images: [])
    <<~HTML
      <!doctype html>
      <html lang="en">
      <head>
        <title>Henry on X: "Walking" / X</title>
        <meta property="og:title" content="Henry (@thoreau) on X">
        <meta property="article:published_time" content="2026-12-06T16:06:33.000Z">
      </head>
      <body>
        <section><h2>Log in or sign up for X</h2><p>See what’s happening and join the conversation</p></section>
        <div hidden id="S:0">
          <article>
            <a href="/thoreau"><img src="https://pbs.twimg.com/profile_images/1/henry_normal.jpg" alt=""></a>
            <a href="/thoreau">Henry</a> <a href="/thoreau">@thoreau</a>
            <div class="whitespace-pre-wrap" dir="auto" lang="en">#{text}</div>
            #{images.map { %(<img alt="Image" src="#{it}">) }.join}
            <a href="/thoreau/status/1862" aria-current="page">4:06 PM · Dec 6, 2026</a>
          </article>
          <article>
            <a href="/emerson">Waldo</a> <a href="/emerson">@emerson</a>
            <div dir="auto" lang="en"><span>A reply with <a href="https://t.co/reply" title="https://example.com/reply">example.com/reply</a></span></div>
            <a href="/emerson/status/1863">3h</a>
          </article>
        </div>
      </body>
      </html>
    HTML
  end

  def x_link(address, short: "https://t.co/abc")
    %(<span><a href="#{short}" title="#{address}">#{address.delete_prefix("https://").truncate(20, omission: "…")}</a></span>)
  end

  # Runs the pipeline with a canned result instead of the Node extractor.
  def extract(article, result = extractor_result)
    Article::Extraction.new(article, extractor: ->(_html, _url) { result }).run
  end

  # The same, with a result per page URL (the default for the others).
  def extract_by_url(article, results)
    Article::Extraction.new(article, extractor: ->(_html, url) { results.fetch(url) { extractor_result } }).run
  end

  def extractor_result(**overrides)
    {
      "title" => "Walking",
      "author" => "Henry David Thoreau",
      "site_name" => "Standard Ebooks",
      "published_at" => "2023-07-01T00:00:00Z",
      "excerpt" => "For this is the secret of successful sauntering.",
      "lead_image_url" => "https://example.com/images/lead.gif",
      "content_html" => '<p>For this is the secret of successful sauntering.</p><figure><img src="/images/figure.png" alt="A figure"></figure><p>Half the walk is but retracing our steps.</p>',
      "word_count" => 16,
      "language" => "en",
      "extractor" => "defuddle"
    }.merge(overrides.stringify_keys)
  end
end
