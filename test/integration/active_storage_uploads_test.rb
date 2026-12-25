require "test_helper"

class ActiveStorageUploadsTest < ActionDispatch::IntegrationTest
  test "a visitor cannot upload files" do
    [ "localhost", "app.localhost" ].each do |host|
      host! host

      assert_no_difference "ActiveStorage::Blob.count" do
        post "/rails/active_storage/direct_uploads", params: { blob: { filename: "a.txt", byte_size: 5, checksum: Digest::MD5.base64digest("hello"), content_type: "text/plain" } }, as: :json
      end
      assert_response :not_found

      blob = ActiveStorage::Blob.create_before_direct_upload!(filename: "a.txt", byte_size: 5, checksum: Digest::MD5.base64digest("hello"), content_type: "text/plain")
      ActiveStorage::Current.set(url_options: { host:, protocol: "http" }) do
        put URI(blob.service_url_for_direct_upload).request_uri, params: "hello", headers: { "Content-Type" => "text/plain" }
      end
      assert_response :not_found
      assert_not blob.service.exist?(blob.key)
    end
  end
end
