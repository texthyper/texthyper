class FoldersController < ApplicationController
  include Pagy::Method

  before_action :load_sidebar, only: :show
  before_action :set_folder, except: :create

  def show
    @sort = session[:sort] = params[:sort].presence_in(Article::SORTS) || session[:sort] || "newest"
    @list = ArticleList.new(current_user, folder: @folder, sort: @sort)
    @pagy, @articles = pagy(@list.articles.with_list_includes, limit: 50)
    render_list
  end

  def create
    folder = current_user.folders.new(params.expect(folder: [ :name ]))
    if folder.save
      redirect_to folder_path(folder), notice: "Folder added."
    else
      redirect_back fallback_location: root_path, alert: folder.errors.full_messages.to_sentence
    end
  end

  def update
    if @folder.update(params.expect(folder: [ :name ]))
      redirect_to return_path || folder_path(@folder), notice: "Folder renamed."
    else
      redirect_to return_path || folder_path(@folder), alert: @folder.errors.full_messages.to_sentence
    end
  end

  def destroy
    @folder.destroy
    redirect_to return_path || root_path, notice: "Folder deleted. Its articles are back in Home.", status: :see_other
  end

  private
    def set_folder
      @folder = current_user.folders.find(params[:id])
    end
end
