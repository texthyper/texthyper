class Api::V1::FoldersController < Api::V1::BaseController
  before_action :set_folder, only: %i[ update destroy ]

  def index
    render json: current_user.folders
  end

  def create
    folder = current_user.folders.new(params.permit(:name, :position))
    folder.save ? render(json: folder, status: :created) : render_errors(folder)
  end

  def update
    @folder.update(params.permit(:name, :position)) ? render(json: @folder) : render_errors(@folder)
  end

  def destroy
    @folder.destroy
    head :no_content
  end

  private
    def set_folder
      @folder = current_user.folders.find(params[:id])
    end
end
