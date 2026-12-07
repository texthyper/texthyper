require "test_helper"

class PageMetaTest < ActionView::TestCase
  test "a page's title and description carry into the link card" do
    view.content_for :title, "Privacy"
    view.content_for :description, "What Texthyper keeps & why."
    render partial: "shared/page_meta"

    assert_select "title", text: "Privacy · Texthyper"
    assert_select "meta[name=description][content='What Texthyper keeps & why.']"
    assert_select "meta[property='og:title'][content='Privacy · Texthyper']"
    assert_select "meta[property='og:description'][content='What Texthyper keeps & why.']"
    assert_select "meta[property='og:image'][content$='/og-image-yellow.png']"
  end
end
