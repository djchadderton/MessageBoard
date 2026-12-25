require "test_helper"

class ChatSmokeTest < ActionDispatch::IntegrationTest
  test "the host session signs in and chats through the mounted engine" do
    user = User.create!(username: "smoke", name: "Sam Smoke", password: "password", admin: true)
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
    assert_select "meta[name='action-cable-url'][content='/cable']"
    assert_select "turbo-cable-stream-source[channel='MessageBoard::TimelineChannel'][data-channel-id='#{channel.id}']"
    assert_select "form.mb-composer[data-controller='message-board--composer']" do
      assert_select "textarea[data-message-board--composer-target='input'][data-composer='input']"
      assert_select "#mb-composer-mentions[data-message-board--composer-target='menu']"
    end
    assert_select "script[type='importmap']" do |elements|
      assert_includes elements.first.text, '"message_board/controllers"'
    end

    post "/chat/channels/#{channel.id}/messages", params: { message: { body: "Hello from the sample host" } }
    assert_response :see_other
    follow_redirect!
    assert_response :success
    assert_select ".mb-message__body", /Hello from the sample host/
    assert_select ".mb-message__author", "Sam Smoke"
    assert_select "article[data-controller='message-board--mention'][data-mb-message]"
    assert_select ".mb-timeline[data-controller='message-board--timeline']" \
                  "[data-message-board--timeline-has-unread-value='false']"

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
    delete "/chat/channels/#{channel.id}/members/#{membership.id}"
    assert_response :see_other
    follow_redirect!
    assert_response :success
    assert_select ".mb-flash--notice", /Smoke Member was removed from #smoke-test/
    assert_not channel.member?(member.id)

    delete "/logout"
    assert_redirected_to "/login"
    get "/chat"
    assert_redirected_to "/login"
  end

  test "the host can request unread and tagged counts for a user" do
    alice = User.create!(username: "counts-alice", name: "Counts Alice", password: "password")
    bob = User.create!(username: "counts-bob", name: "Counts Bob", password: "password")
    channel = MessageBoard::Workspace.for_host_key!("sample-workspace").channels.create!(
      name: "counts-room",
      kind: "public",
      created_by_id: alice.id.to_s
    )
    channel.memberships.create!(user_id: alice.id.to_s)
    channel.memberships.create!(user_id: bob.id.to_s, last_read_message_id: channel.messages.maximum(:id))
    channel.messages.create!(user_id: alice.id.to_s, body: "Plain update")
    channel.messages.create!(user_id: alice.id.to_s, body: "Hey @counts-bob and @channel")

    assert_equal({ unread: 2, tagged: 1 }, MessageBoard.unread_counts_for(bob))
    assert_equal({ unread: 2, tagged: 1 }, MessageBoard.unread_counts_for(bob, workspace_key: "sample-workspace"))
  end
end
