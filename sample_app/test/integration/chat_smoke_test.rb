require "test_helper"

class ChatSmokeTest < ActionDispatch::IntegrationTest
  test "the host session signs in and chats through the mounted engine" do
    user = User.create!(username: "smoke", name: "Sam Smoke", password: "password")

    get "/chat"
    assert_redirected_to "/login"

    post "/login", params: { username: user.username, password: "password" }
    assert_redirected_to "/chat/"
    follow_redirect!
    assert_response :success
    assert_select "header.sample-header", text: /Sam Smoke/
    assert_select "h1", "Channels"

    post "/chat/channels", params: { channel: { name: "Smoke Test", kind: "public" } }
    channel = MessageBoard::Channel.find_by!(name: "smoke-test")
    assert_redirected_to "/chat/channels/#{channel.id}"
    follow_redirect!
    assert_response :success
    assert_select "h1.mb-channel-title", /smoke-test/

    post "/chat/channels/#{channel.id}/messages", params: { message: { body: "Hello from the sample host" } }
    assert_response :see_other
    follow_redirect!
    assert_response :success
    assert_select ".mb-message__body", /Hello from the sample host/
    assert_select ".mb-message__author", "Sam Smoke"

    delete "/logout"
    assert_redirected_to "/login"
    get "/chat"
    assert_redirected_to "/login"
  end
end
