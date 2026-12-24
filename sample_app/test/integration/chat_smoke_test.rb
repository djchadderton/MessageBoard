require "test_helper"

class ChatSmokeTest < ActionDispatch::IntegrationTest
  test "the host session signs in and chats through the mounted engine" do
    user = User.create!(username: "smoke", name: "Sam Smoke", password: "password")
    member = User.create!(username: "smoke-member", name: "Smoke Member", password: "password")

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

    get "/chat/channels/#{channel.id}/members"
    assert_response :success
    assert_select "h1", "Channel members"

    post "/chat/channels/#{channel.id}/members", params: { user_id: member.id }
    assert_response :see_other
    assert_redirected_to "/chat/channels/#{channel.id}/members"
    follow_redirect!
    assert_response :success
    assert_select ".mb-flash--notice", /Smoke Member was added to #smoke-test/

    membership = channel.membership_for(member.id)
    patch "/chat/channels/#{channel.id}/members/#{membership.id}", params: { role: "admin" }
    assert_response :see_other
    follow_redirect!
    assert_response :success
    assert_select ".mb-flash--notice", /Smoke Member is now an admin of #smoke-test/
    assert membership.reload.admin?

    delete "/logout"
    assert_redirected_to "/login"
    get "/chat"
    assert_redirected_to "/login"
  end
end
