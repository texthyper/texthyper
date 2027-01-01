require "application_system_test_case"

class OrganizingTest < ApplicationSystemTestCase
  setup do
    @user = users(:marc)
    @article = articles(:emerson)
    @other = articles(:stevenson)
    sign_in_as @user
  end

  test "moving a selection into a folder made on the spot" do
    select_row @article
    select_row @other
    assert_selector "#bulk_form", text: "2 selected"

    find("#bulk_form [aria-label='Move to folder']").click
    find("#bulk_move_menu input[name=folder_name]").fill_in(with: "Startup jobs").send_keys(:enter)

    assert_text "2 articles moved to Startup jobs."
    assert_selector "#sidebar .nav-item", text: "Startup jobs"
    folder = @user.folders.find_by!(name: "Startup jobs")
    assert_equal [ folder, folder ], [ @article.reload.folder, @other.reload.folder ]
  end

  # An invisible tooltip still takes up room: one that reaches past the edge
  # gives the sidebar a horizontal scrollbar where scrollbars always show.
  test "the sidebar doesn't scroll sideways" do
    find("#sidebar [aria-label='Add folder']", visible: :all).hover

    client, scroll = evaluate_script("(s => [s.clientWidth, s.scrollWidth])(document.getElementById('sidebar'))")
    assert_equal client, scroll
  end

  test "right-click opens the row's menu, and the selection's for several rows" do
    row(@article).right_click
    assert_selector "#menu_article_#{@article.id}:popover-open"

    within("#menu_article_#{@article.id}") { click_on "Move to folder" }
    within "#move_dialog" do
      fill_in placeholder: "New folder…", with: "Reading list"
      click_on "Move"
    end
    assert_text "Moved to Reading list."
    assert_selector "#sidebar .nav-item", text: "Reading list"
    assert_no_selector "#move_dialog[open]"
    assert_equal "Reading list", @article.reload.folder.name

    select_row @article
    select_row @other
    row(@other).right_click
    assert_selector "#bulk_menu:popover-open"
    within("#bulk_menu") { click_on "Archive" }
    assert_text "2 articles archived."
    assert @other.reload.archived?
  end

  test "the a key does what the bar's button says: it unarchives in Archive" do
    archived = articles(:archived)
    visit archive_path
    select_row archived
    assert_selector "#bulk_form [aria-label='Unarchive']"

    find("body").send_keys("a")

    assert_text "1 article moved to Home."
    assert_not archived.reload.archived?
  end

  test "a folder is renamed and deleted from its right-click menu in the sidebar" do
    find("#sidebar .nav-item", text: "Video").right_click
    within("#menu_folder_#{folders(:video).id}:popover-open") { click_on "Rename folder" }
    within "dialog[open]" do
      find("input[name='folder[name]']").fill_in(with: "Watch later")
      click_on "Rename"
    end
    assert_text "Folder renamed."
    assert_equal root_path, page.current_path

    find("#sidebar .nav-item", text: "Watch later").right_click
    accept_confirm { within("#menu_folder_#{folders(:video).id}:popover-open") { click_on "Delete folder" } }
    assert_text "Folder deleted."
    assert_no_selector "#sidebar .nav-item", text: "Watch later"
  end

  test "a folder's own page has its menu in the header" do
    find("#sidebar .nav-item", text: "Video").click
    find("[aria-label='Folder options']").click
    within("#folder_menu:popover-open") { click_on "Rename folder" }
    within "dialog[open]" do
      find("input[name='folder[name]']").fill_in(with: "Watch later")
      click_on "Rename"
    end
    assert_text "Folder renamed."
    assert_selector "h1", text: "Watch later"
  end

  test "a tag is deleted from its right-click menu, and from the header on its own page" do
    find("#sidebar .nav-item", text: "management").right_click
    accept_confirm { within("#menu_tag_#{tags(:management).id}:popover-open") { click_on "Delete tag" } }
    assert_text "Tag deleted."
    assert_no_selector "#sidebar .nav-item", text: "management"

    find("#sidebar .nav-item", text: "longreads").click
    find("[aria-label='Tag options']").click
    accept_confirm { within("#tag_menu:popover-open") { click_on "Delete tag" } }
    assert_no_selector "#sidebar .nav-item", text: "longreads"
    assert_equal root_path, page.current_path
  end

  test "tagging an article from its menu in the list" do
    untagged = articles(:archived)
    visit archive_path
    row(untagged).right_click
    within("#menu_article_#{untagged.id}:popover-open") { click_on "Tags" }
    within "#tag_dialog[open]" do
      fill_in placeholder: "Add a tag", with: "essays"
      click_on "Add"
    end
    assert_no_selector "#tag_dialog[open]"
    assert_selector "#article_#{untagged.id}", text: "#essays"
    assert_equal [ "essays" ], untagged.reload.tags.map(&:name)
  end

  test "tagging and untagging an article in the reader" do
    visit article_path(@article)
    find("#toolbar_article_#{@article.id} [aria-label='Tags']").click
    within "#tag_dialog[open]" do
      assert_text "#management"
      find("[aria-label='Remove longreads']").click
      assert_no_text "#longreads"
      click_on "Done"
    end
    assert_no_link "#longreads"
    assert_link "#management"

    find("#toolbar_article_#{@article.id} [aria-label='Tags']").click
    within "#tag_dialog[open]" do
      fill_in placeholder: "Add a tag", with: "essays"
      click_on "Add"
    end
    assert_link "#essays"
    assert_equal %w[ essays management ], @article.reload.tags.map(&:name).sort
  end

  test "dragging articles onto a sidebar folder" do
    grip(@article).drag_to find("#sidebar .nav-item", text: "Video")
    assert_selector "#article_#{@article.id}", text: "Video"
    assert_equal folders(:video), @article.reload.folder

    select_row @article
    select_row @other
    grip(@other).drag_to find("#sidebar .nav-item", text: "Startups")
    assert_selector "#article_#{@article.id}", text: "Startups"
    assert_selector "#article_#{@other.id}", text: "Startups"
    assert_equal folders(:startups), @article.reload.folder
    assert_equal folders(:startups), @other.reload.folder
  end

  private
    # Centred, so the selection bar at the bottom of the window is not over it.
    def row(article)
      find("article#article_#{article.id}").tap { |row| row.execute_script("this.scrollIntoView({ block: 'center' })") }
    end

    # Off the title: Capybara presses and releases before it drags, which
    # would click the link at the row's centre.
    def grip(article)
      row(article).first(".row-meta")
    end

    # The checkbox fades in on hover, which headless Chrome does not always register in time.
    def select_row(article)
      row(article).find("input[type=checkbox]", visible: :all).execute_script("this.click()")
    end
end
