# OpenAI's domain check for the ChatGPT plugin (docs/directories.md): the
# dashboard at platform.openai.com/plugins hands out a token and fetches it
# from here to see that the plugin's publisher runs this host. The token is
# public and belongs to the Texthyper plugin there.
class Oauth::OpenaiChallengesController < ActionController::API
  TOKEN = "eVsU4e4fcEvd95jhr3RrVQ1DBvgx59VAzrLtSzr_muI"

  def show
    render plain: TOKEN
  end
end
