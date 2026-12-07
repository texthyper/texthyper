# The OpenAPI document for this API (docs/openapi.yml), public so the
# reference at /docs/api and anyone's tooling can read it.
class Api::V1::SpecsController < Api::V1::BaseController
  skip_before_action :authenticate

  def show
    send_file Rails.root.join("docs/openapi.yml"), type: "application/yaml", disposition: "inline"
  end
end
