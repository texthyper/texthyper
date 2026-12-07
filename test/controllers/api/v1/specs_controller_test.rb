require "test_helper"

class Api::V1::SpecsControllerTest < ActionDispatch::IntegrationTest
  test "the OpenAPI document is public and valid" do
    get api_v1_openapi_spec_path
    assert_response :success
    assert_equal "application/yaml", response.media_type

    document = YAML.safe_load(response.body)
    assert_equal "3.1.0", document["openapi"]
    assert_is_valid_document(skooma_openapi_schema)
  end

  test "every API route is in the document" do
    documented = YAML.safe_load_file(Rails.root.join("docs/openapi.yml"))["paths"].flat_map do |path, item|
      item.keys.intersection(%w[ get post patch delete ]).map { |verb| "#{verb.upcase} #{path.gsub(/\{\w+\}/, ":id").delete_suffix(".epub").delete_suffix(".png")}" }
    end

    routes = Rails.application.routes.routes.filter_map do |route|
      path = route.path.spec.to_s.delete_suffix("(.:format)")
      next unless path.start_with?("/api/v1/") && path != "/api/v1/openapi.yml"
      "#{route.verb} #{path.delete_prefix("/api/v1").gsub(/:\w+/, ":id")}"
    end

    assert_empty routes.reject { |route| route.start_with?("PUT ") } - documented
  end
end
