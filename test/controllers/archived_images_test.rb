require "test_helper"

class ArchivedImagesTest < ActionDispatch::IntegrationTest
  test "an archived svg is served as an image, sandboxed so its scripts never run" do
    svg = %(<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><script>alert(document.cookie)</script></svg>)
    blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new(svg), filename: "chart.svg", content_type: "image/svg+xml")

    get rails_service_blob_proxy_path(blob.signed_id, blob.filename)

    assert_response :success
    assert_equal "image/svg+xml", response.media_type
    assert_match(/\Ainline/, response.headers["Content-Disposition"])
    assert_match(/(\A|; )sandbox(;|\z)/, response.headers["Content-Security-Policy"])
  end
end
