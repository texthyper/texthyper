require "test_helper"

class Api::V1::FoldersAndTagsTest < ActionDispatch::IntegrationTest
  include ApiTestHelper

  test "folders crud" do
    body = api_get api_v1_folders_path
    assert_equal %w[Startups Video], body.map { |f| f["name"] }
    assert_equal 1, body.first["article_count"]

    body = api_post api_v1_folders_path, { name: "Essays" }
    assert_response :created
    id = body["id"]

    api_post api_v1_folders_path, { name: "Essays" }
    assert_response :unprocessable_entity

    body = api_patch api_v1_folder_path(id), { name: "Long essays" }
    assert_equal "Long essays", body["name"]

    api_delete api_v1_folder_path(id)
    assert_response :no_content
    assert_equal "Folder", Deletion.last.record_type

    api_delete api_v1_folder_path(folders(:others_folder))
    assert_response :not_found
  end

  test "tags crud" do
    body = api_get api_v1_tags_path
    assert_equal %w[longreads management], body.map { |t| t["name"] }.sort

    body = api_post api_v1_tags_path, { name: "#Design" }
    assert_response :created
    assert_equal "Design", body["name"]

    body = api_patch api_v1_tag_path(body["id"]), { name: "design" }
    assert_equal "design", body["name"]

    api_delete api_v1_tag_path(tags(:management))
    assert_response :no_content
    assert_not_includes articles(:emerson).reload.tag_names, "management"

    api_delete api_v1_tag_path(tags(:others_tag))
    assert_response :not_found
  end
end
