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
