require "application_system_test_case"

class ReadingTest < ApplicationSystemTestCase
  setup do
    @user = users(:marc)
    @article = articles(:emerson)
    sign_in_as @user
  end

  test "the list, its menu and keyboard shortcuts" do
    assert_selector "article[data-article-id]", count: 4

    # The menu button fades in on hover, which headless Chrome does not always register in time.
    find("article#article_#{@article.id} [popovertarget]", visible: :all).execute_script("this.click()")
    within("#menu_article_#{@article.id}") { click_on "Like" }
    assert_selector "article#article_#{@article.id} svg.text-red-500"
    assert @article.reload.liked?

    find("body").send_keys(:arrow_down)
    first_row = Article.find(find("article[data-active=true]")["data-article-id"])
    find("body").send_keys("a")
    assert_no_selector "article#article_#{first_row.id}", wait: 5
    assert first_row.reload.archived?
  end

  test "adding a link with the command palette" do
    click_on "Search"
    assert_selector "#command_palette[open]"
    within "#command_palette" do
      find("input[type=text]").fill_in(with: "painter").send_keys(:enter)
    end
    assert_current_path(/search\?q=painter/)
    assert_selector "article .row-title", text: @article.title

    find("body").send_keys([ :meta, "k" ])
    within "#command_palette" do
      find("input[type=text]").fill_in(with: "https://example.com/dialog-post").send_keys(:enter)
    end
    assert_selector "article .row-title", text: "example.com"
    assert @user.articles.exists?(url: "https://example.com/dialog-post")
  end

  test "reading, highlighting and commenting" do
    click_on @article.title
    assert_selector ".reader-body p", minimum: 1, wait: 10
    assert_selector "mark.th-highlight", count: 2

    select_text("original and not")
    click_on "Highlight"
    assert_selector "mark.th-highlight", count: 3, wait: 5
    assert_equal 3, @article.highlights.count
    assert_equal "original and not", @article.highlights.order(:created_at).last.text

    new_highlight = @article.highlights.order(:created_at).last
    find("body").send_keys("n")
    assert_selector "[data-reader-target=notesList] li", count: 3

    # A mark that wraps onto a second line has its centre between the lines, so click it directly.
    find("mark.th-highlight[data-highlight-id='#{new_highlight.id}']", match: :first).execute_script("this.click()")
    fill_in placeholder: "Add a comment…", with: "Which verses?"
    click_on "Save"
    assert_selector "[data-reader-target=notesList] [data-note=comment]", text: "Which verses?", wait: 5
    assert_equal "Which verses?", new_highlight.reload.comment
  end

  test "the selection toolbar goes away with the selection" do
    click_on @article.title
    assert_selector ".reader-body p", minimum: 1, wait: 10

    select_text("original and not")
    assert_button "Highlight"

    page.execute_script("window.getSelection().removeAllRanges()")
    assert_no_button "Highlight"
  end

  test "text settings apply at once and persist" do
    click_on @article.title
    click_on "Aa"
    click_on "Georgia"
    assert_selector ".reader[data-font=georgia]"
    find("[aria-label='Larger text']").click
    assert_selector ".reader[data-size='4']"
    assert_equal "georgia", @user.reload.font
    assert_equal 4, @user.font_size
  end

  private
    # Selects the first occurrence of text inside the article body.
    def select_text(text)
      page.execute_script(<<~JS, text)
        const body = document.querySelector(".reader-body")
        const walker = document.createTreeWalker(body, NodeFilter.SHOW_TEXT)
        let node
        while ((node = walker.nextNode())) {
          const index = node.data.indexOf(arguments[0])
          if (index === -1) continue
          const range = document.createRange()
          range.setStart(node, index)
          range.setEnd(node, index + arguments[0].length)
          const selection = window.getSelection()
          selection.removeAllRanges()
          selection.addRange(range)
          body.dispatchEvent(new MouseEvent("mouseup", { bubbles: true }))
          break
        }
      JS
    end
end
