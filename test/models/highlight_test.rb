require "test_helper"

class HighlightTest < ActiveSupport::TestCase
  test "stores selectors, defaults the user from the article and bumps the article revision" do
    article = articles(:stevenson)
    before = article.revision
    highlight = article.highlights.create!(quote: { "exact" => "personal identity", "prefix" => "a strong sense of ", "suffix" => ".", "junk" => 1 }, position: { "start" => "177", "end" => "194" }, content_version: "v-stevenson", comment: "  ")

    assert_equal users(:marc), highlight.user
    assert_equal({ "exact" => "personal identity", "prefix" => "a strong sense of ", "suffix" => "." }, highlight.quote)
    assert_equal({ "start" => 177, "end" => 194 }, highlight.position)
    assert_nil highlight.comment
    assert_equal "personal identity", highlight.text
    assert_equal "yellow", highlight.color
    assert_operator article.reload.revision, :>, before
  end

  test "needs a quote or a position, and a known color" do
    highlight = articles(:stevenson).highlights.new
    assert_not highlight.valid?
    assert_includes highlight.errors[:quote], "or position is required"

    highlight = articles(:stevenson).highlights.new(position: { "start" => 1, "end" => 4 }, color: "octarine")
    assert_not highlight.valid?
    assert_includes highlight.errors[:color], "is not included in the list"
  end

  test "destroying leaves a tombstone" do
    highlight = highlights(:sentiment)
    assert_difference "Deletion.count", 1 do
      highlight.destroy
    end
    deletion = Deletion.last
    assert_equal "Highlight", deletion.record_type
    assert_equal highlight.id, deletion.record_id
    assert_equal users(:marc), deletion.user
  end

  test "as_json carries what the api needs" do
    json = highlights(:sentiment).as_json
    assert_equal %i[id article_id quote position content_version color comment revision created_at updated_at], json.keys
  end

  test "as_json fills in the selectors of a highlight that was never located" do
    highlight = articles(:stevenson).highlights.create!(quote: { "exact" => "somewhere in the book" }, position: {})
    json = highlight.as_json

    assert_equal({ "exact" => "somewhere in the book", "prefix" => "", "suffix" => "" }, json[:quote])
    assert_equal({ "start" => 0, "end" => 0 }, json[:position])
  end
end
