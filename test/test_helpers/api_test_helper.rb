# Every response a test gets through these helpers is checked against
# docs/openapi.yml, so the reference can't drift from what the API returns.
module ApiTestHelper
  def api_headers(token = "marc-iphone-token")
    { "Authorization" => "Bearer #{token}", "Accept" => "application/json" }
  end

  def api_get(path, token: "marc-iphone-token", **params)
    get path, params: params, headers: api_headers(token)
    assert_documented
    json
  end

  def api_post(path, body = {}, token: "marc-iphone-token")
    post path, params: body, headers: api_headers(token), as: :json
    assert_documented
    json
  end

  def api_patch(path, body = {}, token: "marc-iphone-token")
    patch path, params: body, headers: api_headers(token), as: :json
    assert_documented
    json
  end

  def api_delete(path, token: "marc-iphone-token")
    delete path, headers: api_headers(token)
    assert_documented
  end

  def assert_documented
    assert_conform_response_schema(response.status)
  end

  def json
    response.body.present? ? JSON.parse(response.body) : nil
  end
end
