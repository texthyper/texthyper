class Api::V1::TagsController < Api::V1::BaseController
  before_action :set_tag, only: %i[ update destroy ]

  def index
    render json: current_user.tags
  end

  def create
    tag = current_user.tags.new(params.permit(:name))
    tag.save ? render(json: tag, status: :created) : render_errors(tag)
  end

  def update
    @tag.update(params.permit(:name)) ? render(json: @tag) : render_errors(@tag)
  end

  def destroy
    @tag.destroy
    head :no_content
  end

  private
    def set_tag
      @tag = current_user.tags.find(params[:id])
    end
end
