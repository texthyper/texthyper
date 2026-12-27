require "test_helper"

class ImportTest < ActiveSupport::TestCase
  setup { @user = users(:marc) }

  POCKET_CSV = <<~CSV
    title,url,time_added,tags,status
    Walking,https://standardebooks.org/ebooks/henry-david-thoreau/essays/text/walking,1690000000,essays|work,unread
    Old thing,https://example.com/old?utm_source=x,1600000000,,archive
  CSV

  INSTAPAPER_CSV = <<~CSV
    URL,Title,Selection,Folder,Timestamp,Tags
    https://example.com/a,Article A,"A sentence worth keeping.",Unread,1700000000,"[""design"", ""essays""]"
    https://example.com/b,Article B,,Archive,1700000100,[]
    https://example.com/c,Article C,,Starred,1700000200,[]
    https://example.com/d,Article D,,Design,1700000300,[]
    https://example.com/e,Article E,,Unread,0,[]
  CSV

  INSTAPAPER_GDPR_BOOKMARKS = <<~'CSV'
    URL,Title,Description,Selection,Author,Words,Published Time,Thumbnail,Contains Video,Saved Time,Liked,Liked Time,Archived,Archived Time,Folder,Read Progress,Read Progress Time
    b'https://example.com/gone',b'It\xe2\x80\x99s gone',b'A page that went away',b'',b'Jane Doe',1200,2012-01-01 10:00:00,b'',False,b'2012-02-01 10:00:00',True,b'2012-02-02 10:00:00',True,b'2012-02-03 10:00:00',0.5,b'2012-02-04 10:00:00',
    b'https://example.com/fresh',b'Fresh',b'',b'',b'',300,b'',b'',False,b'',0,b'',False,b'',0.0,b'',
    b'https://example.com/login',b'Login wall',b'',b'',b'',9,b'',b'',False,b'2013-01-01 10:00:00',0,b'',False,b'',0.0,b'',
    b'https://standardebooks.org/ebooks/ralph-waldo-emerson/essays/text/self-reliance',b'Self-Reliance',b'',b'',b'',11000,b'',b'',False,b'2013-02-01 10:00:00',0,b'',False,b'',0.0,b'',
  CSV

  INSTAPAPER_GDPR_HIGHLIGHTS = <<~'CSV'
    Article ID,Article Name,Highlight,Position,Time,Deleted,Note
    101,b'It\xe2\x80\x99s gone',b'The text Instapaper kept for the page',0,2012-03-01 10:00:00,False,b'Worth keeping'
    101,b'It\xe2\x80\x99s gone',b'A highlight that was deleted',0,2012-03-01 10:00:00,True,
    999,b'An article without a stored copy',b'The soul always hears an admonition in such lines',0,2012-03-02 10:00:00,False,
  CSV

  def instapaper_gdpr_zip
    page = ->(url, words) { JSON.generate("url" => url, "title" => "", "body" => "<p>The text Instapaper kept for the page at #{url}.</p>", "words" => words) }
    zip_with(
      "GDPR-export-1/followers.csv" => "Name,Time Followed\nb'someone',2012-04-09 00:25:46\n",
      "GDPR-export-1/bookmarks.csv" => INSTAPAPER_GDPR_BOOKMARKS,
      "GDPR-export-1/highlights.csv" => INSTAPAPER_GDPR_HIGHLIGHTS,
      "GDPR-export-1/folders.txt" => "Startups\n",
      "GDPR-export-1/permanent_archive/101-its-gone.json" => page.("https://example.com/gone", 120),
      "GDPR-export-1/permanent_archive/101-its-gone.html" => "<html></html>",
      "GDPR-export-1/permanent_archive/102-fresh.json" => page.("https://example.com/fresh", 300),
      "GDPR-export-1/permanent_archive/103-login-wall.json" => page.("https://example.com/login", 9),
      "GDPR-export-1/permanent_archive/104-emerson.json" => page.("https://standardebooks.org/ebooks/ralph-waldo-emerson/essays/text/self-reliance", 11000)
    )
  end

  READWISE_DOCS_CSV = <<~CSV
    Title,URL,ID,Document tags,Saved date,Reading progress,Location,Seen
    Doc one,https://example.com/one,abc,"ai, product",2024-05-01T10:00:00Z,0.5,archive,true
    Doc two,https://example.com/two,def,,2024-05-02T10:00:00Z,0,shortlist,false
  CSV

  READWISE_HIGHLIGHTS_CSV = <<~CSV
    Highlight,Book Title,Book Author,Amazon Book ID,Note,Color,Tags,Location Type,Location,Highlighted at,Document tags
    The sentiment they instil is of more value than any thought they may contain.,Self-Reliance (From Essays, First Series),Ralph Waldo Emerson,,Key line,yellow,,order,1,2024-01-01T00:00:00Z,
    original and not conventional,Self-Reliance (From Essays, First Series),Ralph Waldo Emerson,,,blue,,order,2,2024-01-02T00:00:00Z,
    Something from a book we never saved.,Unknown Book,Nobody,,,yellow,,order,3,2024-01-03T00:00:00Z,
  CSV

  RAINDROP_CSV = <<~CSV
    id,title,note,excerpt,url,folder,tags,created,cover,highlights,favorite
    1,Drop one,,An excerpt,https://example.com/drop,Design,"a, b",2024-03-01T00:00:00Z,,"First passage

    Second passage",true
  CSV

  GOODLINKS_JSON = JSON.generate([
    { "url" => "https://example.com/gl", "title" => "GoodLink", "summary" => "Sum", "tags" => [ "swift" ], "starred" => true, "addedAt" => 1700000000, "readAt" => 1700003600 },
    { "url" => "https://example.com/gl2", "title" => "Unread link", "tags" => [], "starred" => false, "addedAt" => 1700000001 }
  ])

  WALLABAG_JSON = JSON.generate([
    { "url" => "https://example.com/wb", "title" => "Wallabag entry", "content" => "<p>Archived content here.</p>", "tags" => [ "php" ], "is_archived" => 1, "is_starred" => 0, "created_at" => "2024-02-01T00:00:00+0000",
      "annotations" => [ { "quote" => "Archived content", "text" => "a note" } ] }
  ])

  TEXTHYPER_JSON = JSON.generate({ "articles" => [
    { "url" => "https://example.com/th", "title" => "Round trip", "tags" => [ "x" ], "folder" => "Startups", "archived" => false, "liked" => true, "saved_at" => "2024-01-01T00:00:00Z",
      "progress" => { "fraction" => 0.3 },
      "highlights" => [ { "quote" => { "exact" => "trip", "prefix" => "Round ", "suffix" => "" }, "position" => { "start" => 6, "end" => 10 }, "color" => "pink", "comment" => "hi" } ] }
  ] })

  BOOKMARKS_HTML = <<~HTML
    <!DOCTYPE NETSCAPE-Bookmark-file-1>
    <TITLE>Bookmarks</TITLE>
    <H1>Bookmarks</H1>
    <DL><p>
      <DT><H3 ADD_DATE="1">Reading List</H3>
      <DL><p>
        <DT><A HREF="https://example.com/rl" ADD_DATE="1700000000">Reading list item</A>
      </DL><p>
      <DT><H3>Research</H3>
      <DL><p>
        <DT><A HREF="https://example.com/research" ADD_DATE="1700000001" TAGS="a,b">Research item</A>
      </DL><p>
    </DL><p>
  HTML

  POCKET_HTML = <<~HTML
    <!DOCTYPE html>
    <html><body>
    <h1>Unread</h1>
    <ul>
    <li><a href="https://example.com/p1" time_added="1700000000" tags="one,two">Pocket one</a></li>
    </ul>
    <h1>Read Archive</h1>
    <ul>
    <li><a href="https://example.com/p2" time_added="1600000000" tags="">Pocket two</a></li>
    </ul>
    </body></html>
  HTML

  MATTER_MD = <<~MD
    # The Matter Article

    ## Metadata
    * URL: [https://example.com/matter](https://example.com/matter)
    * Author: [[Jane Doe]]
    * Published Date: 2024-01-05
    * Tags: #design #reading

    ## Highlights
    * A highlighted line from Matter ^abc123
        * Note: my thought
    * Another highlight
  MD

  CLIPPINGS = <<~TXT
    \uFEFFSelf-Reliance (From Essays, First Series) (Ralph Waldo Emerson)
    - Your Highlight on page 1 | Location 10-12 | Added on Monday, January 1, 2024 10:00:00 AM

    The soul always hears an admonition in such lines, let the subject be what it may.
    ==========
    Self-Reliance (From Essays, First Series) (Ralph Waldo Emerson)
    - Your Note on page 1 | Location 12 | Added on Monday, January 1, 2024 10:01:00 AM

    This is the point.
    ==========
    Self-Reliance (From Essays, First Series) (Ralph Waldo Emerson)
    - Your Bookmark on page 2 | Location 20 | Added on Monday, January 1, 2024 10:02:00 AM


    ==========
    Some Other Book (Someone)
    - Your Highlight on page 3 | Location 30-31 | Added on Monday, January 1, 2024 10:03:00 AM

    A passage from a book that is not in the library at all.
    ==========
  TXT

  NOTEBOOK_HTML = <<~HTML
    <html><body>
    <div class="bookTitle">Self-Reliance (From Essays, First Series)</div>
    <div class="authors">Ralph Waldo Emerson</div>
    <div class="noteHeading">Highlight (<span class="highlight_blue">blue</span>) - Page 1 · Location 5</div>
    <div class="noteText">I read the other day some verses written by an eminent painter which were original and not</div>
    <div class="noteHeading">Note - Page 1 · Location 5</div>
    <div class="noteText">The opening line</div>
    </body></html>
  HTML

  def entries_for(source, text, filename)
    "Import::#{source.to_s.camelize}".constantize.new(StringIO.new(text), filename: filename).entries
  end

  def zip_with(files)
    buffer = Zip::OutputStream.write_buffer do |zip|
      files.each { |name, content| zip.put_next_entry(name); zip.write(content) }
    end
    buffer.string
  end

  def import!(source, text, filename)
    import = @user.imports.create!(source: source, filename: filename, file: { io: StringIO.new(text), filename: filename })
    perform_enqueued_jobs(only: ImportJob) { import.run_later }
    import.reload
  end

  test "pocket csv" do
    entries = entries_for(:pocket, POCKET_CSV, "part_000000.csv")
    assert_equal 2, entries.size
    assert_equal %w[essays work], entries.first.tags
    assert_equal Time.zone.at(1690000000), entries.first.saved_at
    assert entries.last.archived
  end

  test "pocket zip with csv parts and detection" do
    zip = zip_with("part_000000.csv" => POCKET_CSV)
    assert_equal "pocket", Import.detect_source("pocket.zip", StringIO.new(zip))
    assert_equal 2, entries_for(:pocket, zip, "pocket.zip").size
  end

  test "zip of a csv and article pages imports the csv rows, not the links inside the pages" do
    page = "<html><body><h1>Some Article</h1><p>Read <a href=\"https://example.com/linked\">this</a>.</p></body></html>"
    csv = "title,url,status\nSaved one,https://example.com/saved,unread\n"
    zip = zip_with("matter_data/articles.csv" => csv, "matter_data/html/some-article.html" => page)
    assert_equal "csv", Import.detect_source("matter_data_x.zip", StringIO.new(zip))
    assert_equal %w[https://example.com/saved], entries_for(:pocket, zip, "matter_data_x.zip").map(&:url)
    assert_empty entries_for(:bookmarks, zip_with("page.html" => page), "pages.zip")
  end

  test "pocket html export" do
    entries = entries_for(:pocket, POCKET_HTML, "ril_export.html")
    assert_equal 2, entries.size
    assert_equal %w[one two], entries.first.tags
    assert_not entries.first.archived
    assert entries.last.archived
    assert_equal "pocket", Import.detect_source("ril_export.html", StringIO.new(POCKET_HTML))
  end

  test "instapaper csv" do
    entries = entries_for(:instapaper, INSTAPAPER_CSV, "instapaper-export.csv")
    assert_equal 5, entries.size
    assert_equal "A sentence worth keeping.", entries[0].excerpt
    assert_empty entries[0].highlights
    assert_equal %w[design essays], entries[0].tags
    assert entries[1].archived
    assert entries[2].liked
    assert_equal "Design", entries[3].folder
    assert_equal Time.zone.at(1700000000), entries[4].saved_at
    assert_equal "instapaper", Import.detect_source("x.csv", StringIO.new(INSTAPAPER_CSV))
  end

  test "instapaper gdpr export zip" do
    zip = instapaper_gdpr_zip
    assert_equal "instapaper", Import.detect_source("GDPR-Export.zip", StringIO.new(zip))
    entries = entries_for(:instapaper, zip, "GDPR-Export.zip")
    gone, fresh, login, emerson, orphan = entries

    assert_equal 5, entries.size
    assert_equal "It’s gone", gone.title
    assert_equal "Jane Doe", gone.author
    assert_equal "A page that went away", gone.excerpt
    assert gone.liked
    assert gone.archived
    assert_in_delta 0.5, gone.progress
    assert_equal Time.zone.parse("2012-02-01 10:00:00"), gone.saved_at
    assert_equal Time.zone.parse("2012-01-01 10:00:00"), gone.published_at
    assert_equal "<p>The text Instapaper kept for the page at https://example.com/gone.</p>", gone.content_html
    assert_equal [ [ "The text Instapaper kept for the page", "Worth keeping", Time.zone.parse("2012-03-01 10:00:00") ] ],
      gone.highlights.map { |highlight| [ highlight.text, highlight.note, highlight.created_at ] }

    assert_not fresh.liked
    assert_not fresh.archived
    assert_equal gone.saved_at, fresh.saved_at
    assert_nil login.content_html
    assert emerson.content_html

    assert_nil orphan.url
    assert_equal "An article without a stored copy", orphan.title
    assert_equal [ "The soul always hears an admonition in such lines" ], orphan.highlights.map(&:text)
  end

  test "instapaper gdpr bookmarks.csv on its own" do
    assert_equal "instapaper", Import.detect_source("bookmarks.csv", StringIO.new(INSTAPAPER_GDPR_BOOKMARKS))
    entries = entries_for(:instapaper, INSTAPAPER_GDPR_BOOKMARKS, "bookmarks.csv")
    assert_equal [ "https://example.com/gone", "https://example.com/fresh", "https://example.com/login", articles(:emerson).url ], entries.map(&:url)
    assert entries.none?(&:content_html)
  end

  test "instapaper gdpr export restores the text of pages that failed and merges highlights" do
    import = nil
    assert_enqueued_jobs 3, only: ArticleExtractionJob do
      import = import!("auto", instapaper_gdpr_zip, "GDPR-Export.zip")
    end

    assert import.done?, import.error_message
    assert_equal "instapaper", import.source
    assert_equal 2, import.articles_count
    assert_equal 2, import.user.articles.where(saved_via: "import").count
    assert_equal 2, import.skipped_count
    assert_equal 1, import.report["restored"]
    assert_equal 2, import.highlights_count

    gone = articles(:failed).reload
    assert gone.pending?
    assert_equal "import", gone.original_source
    assert_includes gone.original_html, "The text Instapaper kept for the page at https://example.com/gone."
    assert_equal [ "The text Instapaper kept for the page" ], gone.highlights.map(&:text)

    assert_nil articles(:emerson).reload.original_html
    assert articles(:emerson).ready?
    assert articles(:emerson).highlights.exists?([ "quote->>'exact' LIKE ?", "The soul always hears%" ])
    assert_equal "import", @user.articles.find_by!(url: "https://example.com/fresh").original_source
    assert_nil @user.articles.find_by!(url: "https://example.com/login").original_source
  end

  test "readwise documents csv" do
    entries = entries_for(:readwise, READWISE_DOCS_CSV, "reader.csv")
    assert_equal 2, entries.size
    assert_equal %w[ai product], entries[0].tags
    assert entries[0].archived
    assert_in_delta 0.5, entries[0].progress
    assert entries[1].liked
    assert_equal "readwise", Import.detect_source("x.csv", StringIO.new(READWISE_DOCS_CSV))
  end

  test "readwise highlights csv matches by title" do
    assert_equal "readwise", Import.detect_source("x.csv", StringIO.new(READWISE_HIGHLIGHTS_CSV))
    import = import!("readwise", READWISE_HIGHLIGHTS_CSV, "highlights.csv")
    assert import.done?, import.error_message
    # "The sentiment" already exists; "original and not" exists too (fixture). Nothing new, one unmatched.
    assert_equal 0, import.highlights_count
    assert_equal 1, import.report["unmatched"].size
    assert_equal "Unknown Book", import.report["unmatched"].first["title"]
  end

  test "raindrop csv" do
    entries = entries_for(:raindrop, RAINDROP_CSV, "raindrop.csv")
    assert_equal 1, entries.size
    assert_equal [ "First passage", "Second passage" ], entries[0].highlights.map(&:text)
    assert entries[0].liked
    assert_equal "Design", entries[0].folder
    assert_equal "raindrop", Import.detect_source("x.csv", StringIO.new(RAINDROP_CSV))
  end

  test "generic csv" do
    csv = "Link,Name,Date\nhttps://example.com/g,Generic,2024-01-01\n"
    entries = entries_for(:csv, csv, "x.csv")
    assert_equal "Generic", entries.first.title
    assert_equal "csv", Import.detect_source("x.csv", StringIO.new(csv))
  end

  test "goodlinks json" do
    entries = entries_for(:goodlinks, GOODLINKS_JSON, "goodlinks.json")
    assert_equal 2, entries.size
    assert entries[0].liked
    assert entries[0].archived
    assert_not entries[1].archived
    assert_equal "goodlinks", Import.detect_source("goodlinks.json", StringIO.new(GOODLINKS_JSON))
  end

  test "wallabag json" do
    entries = entries_for(:wallabag, WALLABAG_JSON, "wallabag.json")
    assert_equal 1, entries.size
    assert entries[0].archived
    assert_equal "<p>Archived content here.</p>", entries[0].content_html
    assert_equal "a note", entries[0].highlights.first.note
    assert_equal "wallabag", Import.detect_source("x.json", StringIO.new(WALLABAG_JSON))
  end

  test "omnivore zip" do
    metadata = JSON.generate([ { "id" => "1", "slug" => "walking", "title" => "Walking", "url" => "https://example.com/omni", "author" => "HDT", "labels" => [ { "name" => "essays" } ], "state" => "Archived", "readingProgress" => 42, "savedAt" => "2024-01-01T00:00:00Z" } ])
    highlights = "> First quote\n\nA note about it\n\n> Second quote\n"
    zip = zip_with("metadata_0_to_1.json" => metadata, "content/walking.html" => "<p>Walking content.</p>", "highlights/walking.md" => highlights)
    assert_equal "omnivore", Import.detect_source("omnivore.zip", StringIO.new(zip))
    entries = entries_for(:omnivore, zip, "omnivore.zip")
    assert_equal 1, entries.size
    assert_equal %w[essays], entries[0].tags
    assert entries[0].archived
    assert_in_delta 0.42, entries[0].progress
    assert_equal "<p>Walking content.</p>", entries[0].content_html
    assert_equal [ [ "First quote", "A note about it" ], [ "Second quote", nil ] ], entries[0].highlights.map { |h| [ h.text, h.note ] }
  end

  test "matter data export" do
    history = <<~CSV
      Title,Author,Publisher,URL,Tags,Word Count,In Queue,Favorited,Read,Highlight Count,Last Interaction Date,File Id
      I gave ChatGPT&rsquo;s mode a try,Graham Barlow,Tech Radar,https://example.com/chatgpt,ai;sent to kindle,1063,True,True,False,1,2026-07-25 00:06:58,content_1.html
      Read one,,,https://example.com/read,,10,False,False,True,0,2026-07-24 00:00:00,content_2.html
    CSV
    highlights = "Text,Highlighted Date,Note,Title,Author,Publisher\nA passage,2026-01-07 11:02:24,my note,I gave ChatGPT&rsquo;s mode a try,,\n"
    page = "<html><body><div class=\"container\"><h1>Title</h1><h4>Graham Barlow</h4><p>The text with <a href=\"https://example.com/link\">a link</a>.</p></div></body></html>"
    zip = zip_with(
      "matter_data_x/_matter_history.csv" => history, "matter_data_x/_matter_highlights.csv" => highlights,
      "matter_data_x/_matter_subscriptions.csv" => "Type,Name,Email,URL,Subscribed Date\nNewsletter,N,n@example.com,https://example.com/newsletter,2024-04-22 17:29:12\n",
      "matter_data_x/content_1.html" => page
    )
    assert_equal "matter", Import.detect_source("matter_data_x.zip", StringIO.new(zip))
    first, second = entries_for(:matter, zip, "matter_data_x.zip")
    assert_equal "I gave ChatGPT’s mode a try", first.title
    assert_equal %w[ai sent\ to\ kindle], first.tags
    assert_not first.archived
    assert first.liked
    assert_equal Time.zone.parse("2026-07-25 00:06:58"), first.saved_at
    assert_equal "<p>The text with <a href=\"https://example.com/link\">a link</a>.</p>", first.content_html
    assert_equal [ [ "A passage", "my note" ] ], first.highlights.map { |h| [ h.text, h.note ] }
    assert second.archived
    assert_equal 1.0, second.progress
    assert_nil second.content_html
  end

  test "matter markdown" do
    entries = entries_for(:matter, MATTER_MD, "The Matter Article.md")
    assert_equal 1, entries.size
    entry = entries.first
    assert_equal "https://example.com/matter", entry.url
    assert_equal "The Matter Article", entry.title
    assert_equal "Jane Doe", entry.author
    assert_equal %w[design reading], entry.tags
    assert_equal [ [ "A highlighted line from Matter", "my thought" ], [ "Another highlight", nil ] ], entry.highlights.map { |h| [ h.text, h.note ] }
    assert_equal "matter", Import.detect_source("x.md", StringIO.new(MATTER_MD))
    assert_equal "matter", Import.detect_source("x.zip", StringIO.new(zip_with("a.md" => MATTER_MD)))
  end

  test "bookmarks html" do
    entries = entries_for(:bookmarks, BOOKMARKS_HTML, "bookmarks.html")
    assert_equal 2, entries.size
    assert_nil entries[0].folder
    assert_equal "Research", entries[1].folder
    assert_equal %w[a b], entries[1].tags
    assert_equal "bookmarks", Import.detect_source("bookmarks.html", StringIO.new(BOOKMARKS_HTML))
  end

  test "url list" do
    text = "https://example.com/1\n[Titled](https://example.com/2)\nMy page - https://example.com/3\nnot a url\n"
    entries = entries_for(:urls, text, "links.txt")
    assert_equal 3, entries.size
    assert_equal "Titled", entries[1].title
    assert_equal "My page", entries[2].title
    assert_equal "urls", Import.detect_source("links.txt", StringIO.new(text))
  end

  test "texthyper json round trip" do
    assert_equal "texthyper", Import.detect_source("articles.json", StringIO.new(TEXTHYPER_JSON))
    import = import!("texthyper", TEXTHYPER_JSON, "articles.json")
    assert import.done?, import.error_message
    assert_equal 1, import.articles_count
    article = @user.articles.find_by!(url: "https://example.com/th")
    assert_equal "Startups", article.folder.name
    assert article.liked?
    assert_equal %w[x], article.tag_names
    assert_in_delta 0.3, article.progress_fraction
    highlight = article.highlights.first
    assert_equal({ "start" => 6, "end" => 10 }, highlight.position)
    assert_equal "pink", highlight.color
    assert_equal "hi", highlight.comment
  end

  test "importing a starter article makes it the reader's own, with the file's state" do
    @user.add_starter_articles
    reading = @user.articles.find_by!(title: "Reading")

    import!("pocket", "title,url,time_added,tags,status\nReading,#{reading.url},1700000000,books,archive\n", "pocket.csv")

    assert_equal "import", reading.reload.saved_via
    assert reading.archived?
    assert_equal [ "books" ], reading.tag_names
    assert_equal Time.zone.at(1700000000), reading.saved_at
    assert_operator reading.word_count, :>, 3_500
  end

  test "writing entries creates articles, skips duplicates, queues extraction" do
    import = nil
    assert_enqueued_jobs 1, only: ArticleExtractionJob do
      import = import!("pocket", "title,url,time_added,tags,status\nDup,#{articles(:emerson).url},1,,unread\nNew,https://example.com/new,1700000000,t1|t2,archive\n", "pocket.csv")
    end
    assert import.done?, import.error_message
    assert_equal 1, import.articles_count
    assert_equal 1, import.skipped_count
    article = @user.articles.find_by!(url: "https://example.com/new")
    assert article.archived?
    assert_equal %w[t1 t2], article.tag_names
    assert_equal Time.zone.at(1700000000), article.saved_at
    assert_not import.file.attached?
  end

  test "kindle clippings anchor in the article text" do
    assert_equal "kindle", Import.detect_source("My Clippings.txt", StringIO.new(CLIPPINGS))
    import = import!("kindle", CLIPPINGS, "My Clippings.txt")
    assert import.done?, import.error_message
    assert_equal 1, import.highlights_count
    highlight = articles(:emerson).highlights.find_by("quote->>'exact' LIKE 'The soul%'")
    assert_equal "The soul always hears an admonition in such lines, let the subject be what it may.", highlight.text
    assert_equal Time.zone.parse("2024-01-01 10:00:00"), highlight.created_at
    assert_equal "This is the point.", highlight.comment
    assert_equal articles(:emerson).content_version, highlight.content_version
    text = articles(:emerson).normalized_text
    assert_equal highlight.text, text[highlight.position["start"]...highlight.position["end"]]
    assert_equal 1, import.report["unmatched"].size
  end

  test "kindle notebook export" do
    assert_equal "kindle", Import.detect_source("notebook.html", StringIO.new(NOTEBOOK_HTML))
    entries = entries_for(:kindle, NOTEBOOK_HTML, "notebook.html")
    assert_equal 1, entries.size
    highlight = entries.first.highlights.first
    assert_equal "blue", highlight.color
    assert_equal "The opening line", highlight.note
  end

  test "auto source is detected when run" do
    import = import!("auto", GOODLINKS_JSON, "GoodLinks.json")
    assert_equal "goodlinks", import.source
    assert import.done?, import.error_message
    assert_equal 2, import.articles_count
  end

  test "a broken file fails cleanly" do
    import = import!("goodlinks", "not json", "x.json")
    assert import.failed?
    assert_match(/JSON/, import.error_message)
  end

  test "locate handles curly quotes and dashes loosely" do
    article = articles(:emerson)
    article.update_columns(content_html: "<p>He said “don't — ever” again.</p>")
    located = article.locate("He said \"don't - ever\" again.")
    assert_equal "He said “don't — ever” again.", located[:quote]["exact"]
  end

  test "locate doesn't search for a passage of any length" do
    article = articles(:emerson)
    article.update_columns(content_html: "<p>#{"a" * 6_000}</p>")
    assert article.locate("a" * 5_000)
    assert_nil article.locate("a" * 5_001)
  end

  test "locate gives up on a passage that takes too long to match" do
    article = articles(:emerson)
    article.update_columns(content_html: "<p>#{"a" * 200_000}</p>")
    timeout, Regexp.timeout = Regexp.timeout, 0.05
    assert_nil article.locate("a" * 4_999 + "b")
  ensure
    Regexp.timeout = timeout
  end
end
