require "test_helper"

class Article::SanitizerTest < ActiveSupport::TestCase
  test "keeps article markup and drops scripts, styles and classes; ids are kept prefixed" do
    html = '<div class="x" id="y" style="color:red"><h2 onclick="evil()">Title</h2><p>Hi <strong>there</strong></p><script>alert(1)</script><style>p{}</style><iframe src="x"></iframe></div>'
    clean = Article::Sanitizer.sanitize(html)
    assert_equal '<div id="th-y"><h2>Title</h2><p>Hi <strong>there</strong></p></div>', clean
  end

  test "footnote links stay in the page and point at the prefixed id" do
    html = '<p>Claim<sup><a href="#fn1" id="ref1">1</a></sup> and <a href="https://example.com/posts/1#fn2">two</a>.</p><ol><li id="fn1">Note one <a href="#ref1">↩</a></li></ol>'
    clean = Article::Sanitizer.sanitize(html, base_url: "https://example.com/posts/1")
    assert_includes clean, '<a href="#th-fn1" id="th-ref1" data-footnote="">1</a>'
    assert_includes clean, '<a href="#th-fn2" data-footnote="">two</a>'
    assert_includes clean, '<li id="th-fn1">Note one <a href="#th-ref1" data-footnote="">↩</a></li>'
    assert_not_includes clean, 'target="_blank" href="#'
  end

  test "named anchors become ids, including the markers the extractor carries them through as" do
    html = '<p>Claim[<a href="#f1n">1</a>]</p><p>[<a name="f1n">1</a>] Note one</p><p>[<a href="#th-anchor:f2n">2</a>] Note two</p>'
    clean = Article::Sanitizer.sanitize(html, base_url: "https://example.com/essay.html")
    assert_includes clean, '<a href="#th-f1n" data-footnote="">1</a>'
    assert_includes clean, '<a id="th-f1n">1</a>'
    assert_includes clean, '<a id="th-f2n">2</a>'
    assert_not_includes clean, "th-anchor"
  end

  test "formulas keep their presentation MathML; a display formula gets a wrapper that can scroll" do
    html = '<p>So <math xmlns="http://www.w3.org/1998/Math/MathML" class="x" id="m" data-latex="a^2" alttext="a^2"><semantics><msup><mi mathvariant="normal">a</mi><mn>2</mn></msup><annotation encoding="application/x-tex">a^2</annotation></semantics></math> and</p>' \
      '<p><math display="block"><mfrac linethickness="0"><mi>a</mi><mspace width="1em"></mspace></mfrac></math></p>'
    assert_equal '<p>So <math><semantics><msup><mi mathvariant="normal">a</mi><mn>2</mn></msup></semantics></math> and</p>' \
      '<p><span data-formula=""><math display="block"><mfrac linethickness="0"><mi>a</mi><mspace width="1em"></mspace></mfrac></math></span></p>', Article::Sanitizer.sanitize(html)
  end

  test "an inline formula too long for a phone's line gets the wrapper too" do
    long = "<math>#{"<mi>x</mi><mo>+</mo>" * 21}</math>"
    assert_equal %(<p>So <span data-formula="long">#{long}</span>.</p>), Article::Sanitizer.sanitize("<p>So #{long}.</p>")
  end

  test "nothing but presentation MathML survives inside a formula" do
    {
      '<math><mi href="https://example.com" xlink:href="javascript:alert(1)" onclick="alert(1)" style="color:red">a</mi></math>' => "<math><mi>a</mi></math>",
      '<math><annotation-xml encoding="text/html"><script>alert(1)</script><img src=x onerror=alert(1)></annotation-xml><mi>a</mi></math>' => "<math><mi>a</mi></math>",
      '<math><mtext><table><mglyph><style><!--</style><img title="--&gt;&lt;img src=1 onerror=alert(1)&gt;">' => "<math><mtext></mtext></math>",
      '<math><mi><style><img src=x onerror=alert(1)></style></mi><mtext><b>bold</b><img src="https://example.com/a.png"><a href="https://example.com">link</a></mtext></math>' => "<math><mi></mi><mtext>boldlink</mtext></math>",
      '<math><maction actiontype="statusline#https://example.com"><mi>a</mi><mi>b</mi></maction></math>' => "<math><mi>a</mi></math>",
      '<math><mtext><svg><script>alert(1)</script></svg><mglyph src="https://example.com/a.png"></mglyph>x</mtext></math>' => "<math><mtext>x</mtext></math>",
      "<p><mi>a</mi> stray <mtext>b</mtext></p>" => "<p>a stray b</p>",
      '<p>TeX nobody typeset: <math display="block">x^2 &lt; y</math></p>' => "<p>TeX nobody typeset: x^2 &lt; y</p>"
    }.each do |html, clean|
      assert_equal clean, Article::Sanitizer.sanitize(html)
      assert_equal clean, Nokogiri::HTML5.fragment(clean).to_html, "reads back the same"
    end
  end

  test "MathML outside the allowlist that can be said in it is rewritten, not lost" do
    {
      "<math><mi>f</mi><mfenced><mi>a</mi><mi>b</mi></mfenced></math>" => "<math><mi>f</mi><mrow><mo>(</mo><mi>a</mi><mo>,</mo><mi>b</mi><mo>)</mo></mrow></math>",
      '<math><mfenced open="[" close="]" separators=""><mi>a</mi><mi>b</mi></mfenced></math>' => "<math><mrow><mo>[</mo><mi>a</mi><mi>b</mi><mo>]</mo></mrow></math>",
      "<math><mtable><mlabeledtr><mtd><mtext>(1)</mtext></mtd><mtd><mi>a</mi></mtd></mlabeledtr></mtable></math>" => "<math><mtable><mtr><mtd><mtext>(1)</mtext></mtd><mtd><mi>a</mi></mtd></mtr></mtable></math>",
      "<math><mstack><mn>12</mn><mn>34</mn></mstack></math>" => "<math><mn>12</mn><mn>34</mn></math>"
    }.each { |html, clean| assert_equal clean, Article::Sanitizer.sanitize(html) }
  end

  test "a page of formulas is cleaned in time that grows with its length" do
    html = '<p>So <math display="block"><mrow><msup><mi>a</mi><mn>2</mn></msup><mo>+</mo><msup><mi>b</mi><mn>2</mn></msup><mo>=</mo><msup><mi>c</mi><mn>2</mn></msup></mrow></math></p>' * 600
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    Article::Sanitizer.sanitize(html)
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 5
  end

  test "column alignment listed on a formula's table or row moves to its cells" do
    html = '<math><mtable columnalign="right left"><mtr><mtd><mi>a</mi></mtd><mtd columnalign="center"><mi>b</mi></mtd><mtd><mi>c</mi></mtd></mtr><mtr columnalign="left"><mtd columnalign="javascript:x"><mi>d</mi></mtd></mtr></mtable></math>'
    assert_equal '<math><mtable><mtr><mtd columnalign="right"><mi>a</mi></mtd><mtd columnalign="center"><mi>b</mi></mtd><mtd columnalign="left"><mi>c</mi></mtd></mtr><mtr><mtd><mi>d</mi></mtd></mtr></mtable></math>', Article::Sanitizer.sanitize(html)
  end

  test "text laid out with double line breaks becomes paragraphs" do
    html = "<font>July 2023 <br> <br> First <i>point</i>.<br>Same paragraph. <br><br> Second point.<br><br><blockquote>Quoted</blockquote>Last one.</font>"
    clean = Article::Sanitizer.sanitize(html)
    assert_equal "<p>July 2023</p><p>First <i>point</i>.<br>Same paragraph.</p><p>Second point.</p><blockquote>Quoted</blockquote><p>Last one.</p>", clean
  end

  test "loose text without double line breaks is left alone" do
    html = "<div>One line<br>and another <b>bold</b> one</div>"
    assert_equal html, Article::Sanitizer.sanitize(html)
  end

  test "a table cell that is one paragraph holds its text directly" do
    html = "<table><tr><th><p>Metric</p></th><td> <p>383k<sup>1</sup></p> </td><td><p>One</p><p>Two</p></td><td><p dir=\"rtl\">Three</p></td></tr></table>"
    clean = Article::Sanitizer.sanitize(html)
    assert_includes clean, "<th>Metric</th>"
    assert_includes clean, "<td> 383k<sup>1</sup> </td>"
    assert_includes clean, "<td><p>One</p><p>Two</p></td>"
    assert_includes clean, '<td><p dir="rtl">Three</p></td>'
  end

  test "resolves relative urls, opens links in a new tab, drops tracking pixels and srcset" do
    html = '<p><a href="/about">About</a> <img src="images/a.png" srcset="a.png 1x" alt="a"> <img src="https://t.co/p.gif" width="1" height="1"></p>'
    clean = Article::Sanitizer.sanitize(html, base_url: "https://example.com/posts/1")
    assert_includes clean, '<a href="https://example.com/about" rel="noopener noreferrer" target="_blank">About</a>'
    assert_includes clean, '<img src="https://example.com/posts/images/a.png" alt="a" loading="lazy">'
    assert_not_includes clean, "t.co"
    assert_not_includes clean, "srcset"
  end

  test "unwraps picture elements to their img" do
    html = '<figure><picture><source srcset="https://example.com/big.webp 2x, https://example.com/small.webp 1x" type="image/webp"><img src="https://example.com/a.jpg"></picture><figcaption>Cap</figcaption></figure>'
    clean = Article::Sanitizer.sanitize(html)
    assert_equal '<figure><img src="https://example.com/a.jpg" loading="lazy"><figcaption>Cap</figcaption></figure>', clean
  end

  test "drops javascript links and empty paragraphs" do
    html = '<p><a href="javascript:alert(1)">x</a></p><p> </p><p><br></p><p>Kept</p>'
    clean = Article::Sanitizer.sanitize(html)
    assert_not_includes clean, "javascript"
    assert_not_includes clean, "href"
    assert_equal "<p><a>x</a></p><p><br></p><p>Kept</p>", clean
  end

  test "punctuation stranded between a heading and the next block joins the heading" do
    html = "<div><h2>Welcome to Wikipedia</h2>, <p>the free encyclopedia.</p></div>"
    assert_equal "<div><h2>Welcome to Wikipedia,</h2><p>the free encyclopedia.</p></div>", Article::Sanitizer.sanitize(html)

    html = "<div><h2>Hi</h2>: <em>sub</em> rest</div>"
    assert_equal html, Article::Sanitizer.sanitize(html)
  end

  test "a paragraph repeating the caption of the figure before it is dropped" do
    html = '<div> <figure><img src="https://example.com/a.jpg" alt="William Hartnell"> <figcaption>William Hartnell</figcaption></figure> <p>William  Hartnell</p></div><p>Body</p>'
    clean = Article::Sanitizer.sanitize(html)
    assert_equal 1, clean.scan("Hartnell</").size
    assert_includes clean, "<figcaption>William Hartnell</figcaption>"
    assert_includes clean, "<p>Body</p>"
  end

  test "a paragraph after a figure that says something else stays" do
    html = '<div><figure><img src="https://example.com/a.jpg" alt="Alt" loading="lazy"><figcaption>Alt</figcaption></figure><p>First paragraph.</p></div>'
    assert_equal html, Article::Sanitizer.sanitize(html)

    html = '<div><figure><img src="https://example.com/a.jpg" alt="" loading="lazy"><figcaption></figcaption></figure><p>First paragraph.</p></div>'
    assert_includes Article::Sanitizer.sanitize(html), "<p>First paragraph.</p>"
  end

  test "a one-row layout table of blocks becomes plain blocks" do
    html = '<table role="Presentation" width="100%"><tbody><tr><td width="50%"><img src="https://example.com/a.jpg" alt="a"></td><td colspan="2"><p>Text</p></td></tr></tbody></table>'
    assert_equal '<div><div><img src="https://example.com/a.jpg" alt="a" loading="lazy"></div><div><p>Text</p></div></div>', Article::Sanitizer.sanitize(html)
  end

  test "data tables, and layout tables with rows or only a few words per cell, keep their shape" do
    [
      "<table><tbody><tr><td><p>A</p></td><td><p>B</p></td></tr></tbody></table>",
      '<table role="presentation"><tbody><tr><td>a + b = c</td><td>(1)</td></tr></tbody></table>',
      '<table role="presentation"><tbody><tr><td><p>Verse</p></td><td><p>Translation</p></td></tr><tr><td><p>Verse 2</p></td><td><p>Translation 2</p></td></tr></tbody></table>'
    ].each do |html|
      assert_equal 1, Article::Sanitizer.sanitize(html).scan("<table").size, html
    end
  end

  test "drops list items that hold only a small unlabelled icon, and lists left empty" do
    html = '<ul><li> <img src="https://example.com/logo.png" alt="" width="35" height="35"> </li><li>Kept</li></ul><ul><li><img src="https://example.com/logo.png" alt="" width="35" height="41"></li></ul><ul><li><img src="https://example.com/photo.jpg" alt="" width="800" height="600"></li><li><img src="https://example.com/chart.png"></li><li><img src="https://example.com/wide.png" alt="" width="50%" height="40"></li></ul>'
    clean = Article::Sanitizer.sanitize(html)
    assert_equal '<ul><li>Kept</li></ul><ul><li><img src="https://example.com/photo.jpg" alt="" width="800" height="600" loading="lazy"></li><li><img src="https://example.com/chart.png" loading="lazy"></li><li><img src="https://example.com/wide.png" alt="" width="50%" height="40" loading="lazy"></li></ul>', clean
  end

  test "footnote numbers that follow each other are set apart" do
    html = '<p>Done.<sup id="fnref:4"><a href="#fn:4">4</a></sup><sup id="fnref:5"><a href="#fn:5">5</a></sup> Next x<sup>2</sup><sup>3</sup>.</p>'
    clean = Article::Sanitizer.sanitize(html)
    assert_includes clean, "4</a></sup> <sup"
    assert_includes clean, "<sup>2</sup><sup>3</sup>"
  end

  test "text_of separates blocks and collapses whitespace" do
    assert_equal "One two three four", Article::Sanitizer.text_of("<p>One\n two</p><ul><li>three</li><li>four</li></ul>")
  end

  test "markdown_of keeps the shape of the text and drops the rest" do
    html = <<~HTML
      <h2>The <em>first</em> step</h2>
      <p>Decide what to <a href="https://example.com">work on</a>.<br>Then start.</p>
      <figure><img src="https://example.com/a.png" alt="A chart"><figcaption>A chart.</figcaption></figure>
      <ol><li>Aptitude</li><li>Interest</li></ol>
      <blockquote><p>Pick something</p><ul><li>and go</li></ul></blockquote>
      <pre><code>def great
        work
      end</code></pre>
      <!-- tracking -->
      <div><span>Loose text</span><hr><table><tr><td>a</td><td>b</td></tr></table></div>
    HTML

    assert_equal <<~MARKDOWN.chomp, Article::Sanitizer.markdown_of(html)
      ## The first step

      Decide what to work on. Then start.

      A chart.

      1. Aptitude

      2. Interest

      > Pick something

      > - and go

      ```
      def great
        work
      end
      ```

      Loose text

      ---

      a b
    MARKDOWN
  end
end
