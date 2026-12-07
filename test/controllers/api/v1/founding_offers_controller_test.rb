require "test_helper"

class Api::V1::FoundingOffersControllerTest < ActionDispatch::IntegrationTest
  test "the offer is public and open while places are left" do
    get api_v1_founding_offer_path
    assert_response :success
    assert_equal({ "open" => true, "limit" => User.founding_limit }, response.parsed_body)
  end

  test "the offer is closed once the places are taken" do
    User.stub(:founding_taken, User.founding_limit) do
      get api_v1_founding_offer_path
    end
    assert_not response.parsed_body["open"]
  end
end
