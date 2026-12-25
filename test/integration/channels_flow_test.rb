# frozen_string_literal: true

require "test_helper"

class MessageBoardChannelsFlowTest < ActionDispatch::IntegrationTest
  setup do
    @alice = create_host_user(username: "integration-alice", name: "Integration Alice")
    @bob = create_host_user(username: "integration-bob", name: "Integration Bob")
    @carol = create_host_user(username: "integration-carol", name: "Integration Carol", admin: true)
    @workspace = default_workspace
  end

  test "unauthenticated visitors are sent to the host login page" do
    get host_paths.message_board_path

    assert_redirected_to host_paths.login_path
    follow_redirect!
    assert_response :success
    assert_select "h1", /A chat board/
  end

  test "a signed-in user sees the engine mounted inside the host layout" do
    sign_in_as @alice
    get host_paths.message_board_path

    assert_response :success
    assert_select "header.sample-header", text: /Integration Alice/
    assert_select ".mb-sidebar__workspace", "Sample Workspace"
    assert_select ".mb-sidebar__heading a[href=?]", chat_paths.channels_path, text: "Channels"
    assert_select ".mb-sidebar .mb-channel-link", /general/
    assert_select "h1", "Channels"
    assert_select ".mb-section[aria-labelledby='your-channels-heading'] .mb-card__title", "general"
    assert_equal "general", @workspace.default_channel.name
    assert @workspace.default_channel.member?(@alice.id)
    assert_select ".mb-empty h3", count: 0
  end

  test "the standalone layout loads the engine importmap entry point" do
    channel = create_channel(workspace: @workspace, name: "standalone-layout", creator: @alice)
    sign_in_as @alice
    previous_layout = MessageBoard.config.layout
    MessageBoard.config.layout = "message_board/application"

    get chat_paths.channel_path(channel)

    assert_response :success
    assert_select "meta[name='action-cable-url'][content='/cable']"
    assert_select "script[type='importmap']" do |elements|
      assert_includes elements.first.text, '"message_board/application"'
    end
    assert_select "script[type='module']", text: /import "message_board\/application"/
    assert_select "form.mb-composer[data-controller='message-board--composer']"
    assert_select ".mb-timeline[data-controller='message-board--timeline']"
  ensure
    MessageBoard.config.layout = previous_layout
  end

  test "a user can create a public channel and becomes its first member" do
    sign_in_as @alice
    get host_paths.message_board_path
    assert_response :success
    assert_select ".mb-sidebar .mb-channel-link", /general/
    assert_select ".mb-section[aria-labelledby='your-channels-heading'] .mb-card__title", "general"

    assert_difference(
      -> { MessageBoard::Channel.count } => 1,
      -> { MessageBoard::ChannelMembership.count } => 1
    ) do
      post chat_paths.channels_path, params: {
        channel: {name: "Product Design", topic: "Ship the next release", kind: "public"}
      }
    end

    channel = MessageBoard::Channel.order(:id).last
    membership = channel.memberships.find_by!(user_id: @alice.id.to_s)

    assert_equal "product-design", channel.name
    assert_equal "Ship the next release", channel.topic
    assert_equal @alice.id.to_s, channel.created_by_id
    assert_not membership.respond_to?(:role)
    assert_redirected_to chat_paths.channel_path(channel)

    follow_redirect!
    assert_response :success
    assert_select ".mb-flash--notice", /Channel created/
    assert_select "h1.mb-channel-title", /product-design/
    assert_select ".mb-role-pill", count: 0
    assert_select ".mb-sidebar .mb-channel-link.is-active", /product-design/
  end

  test "invalid or duplicate channel names re-render the form with errors" do
    sign_in_as @alice
    channel_count = MessageBoard::Channel.count

    post chat_paths.channels_path, params: {channel: {name: "!!!", kind: "public"}}
    assert_response :unprocessable_entity
    assert_select ".mb-errors", /We could not create this channel/

    post chat_paths.channels_path, params: {channel: {name: "GENERAL", kind: "public"}}
    assert_response :unprocessable_entity
    assert_select ".mb-errors", /Name has already been taken/

    assert_equal channel_count, MessageBoard::Channel.count
  end

  test "a private channel is hidden from non-members and cannot be read or joined" do
    private_channel = create_channel(workspace: @workspace, name: "secret-project", kind: "private", creator: @alice)
    message = private_channel.messages.create!(user_id: @alice.id.to_s, body: "Private roadmap")

    sign_in_as @bob
    get host_paths.message_board_path
    assert_response :success
    assert_select ".mb-sidebar__workspace"
    assert_no_match "secret-project", response.body

    get chat_paths.channel_path(private_channel)
    assert_response :not_found

    post chat_paths.channel_membership_path(private_channel)
    assert_response :not_found
    assert_not private_channel.member?(@bob.id)

    post chat_paths.channel_messages_path(private_channel), params: {message: {body: "Sneaking in"}}
    assert_response :not_found
    assert_not_includes MessageBoard::Message.pluck(:body), "Sneaking in"
    assert_equal "Private roadmap", message.reload.body
  end

  test "a signed-in non-member can read and post in a public channel without joining" do
    channel = create_channel(workspace: @workspace, name: "launch", topic: "Launch updates", creator: @alice)
    channel.messages.create!(user_id: @alice.id.to_s, body: "Old public message")

    sign_in_as @bob
    get host_paths.message_board_path
    assert_response :success
    assert_select ".mb-card__title a[href=?]", chat_paths.channel_path(channel), text: "launch"
    assert_select "a[href=?]", chat_paths.channel_path(channel), text: "Open"
    assert_select "form[action=?] button", chat_paths.channel_membership_path(channel), text: "Join"
    assert_select ".mb-sidebar .mb-channel-link", count: 1
    assert_select ".mb-sidebar .mb-channel-link", /general/

    get chat_paths.channel_path(channel)
    assert_response :success
    assert_select ".mb-channel-title", /launch/
    assert_select ".mb-channel-topic", "Launch updates"
    assert_select ".mb-message__body", /Old public message/
    assert_select "form.mb-composer"
    assert_select "form[action=?] button", chat_paths.channel_membership_path(channel), text: "Join channel"
    assert_select "form[action=?] button", chat_paths.channel_membership_path(channel), text: "Leave channel", count: 0
    assert_not channel.member?(@bob.id)

    message_count = channel.messages.count
    assert_no_difference -> { MessageBoard::ChannelMembership.count } do
      assert_difference -> { channel.messages.count } => 1 do
        post chat_paths.channel_messages_path(channel), params: {message: {body: "Hello from a non-member"}}
      end
    end
    assert_equal message_count + 1, channel.messages.count
    assert_response :see_other

    new_message = channel.messages.order(:id).last
    assert_equal @bob.id.to_s, new_message.user_id
    assert_redirected_to chat_paths.channel_path(channel, anchor: "message-#{new_message.id}")
    assert_not channel.member?(@bob.id)

    follow_redirect!
    assert_response :success
    assert_select ".mb-message__body", /Hello from a non-member/
    assert_select ".mb-message__author", "Integration Bob"
    assert_select ".mb-sidebar .mb-channel-link", count: 1
    assert_select ".mb-sidebar .mb-channel-link", /general/
    assert_select ".mb-sidebar .mb-badge", count: 0

    get host_paths.message_board_path
    assert_response :success
    assert_select ".mb-section[aria-labelledby='your-channels-heading'] .mb-card__title", "general"
    assert_select ".mb-section[aria-labelledby='discover-heading'] .mb-card__title", /launch/
    assert_select ".mb-sidebar .mb-badge", count: 0
  end

  test "a user can join a public channel to follow it and post as a member" do
    channel = create_channel(workspace: @workspace, name: "follow-room", topic: "Follow updates", creator: @alice)
    channel.messages.create!(user_id: @alice.id.to_s, body: "Old public message")

    sign_in_as @bob
    get chat_paths.channel_path(channel)
    assert_response :success
    assert_select ".mb-message__body", /Old public message/

    post chat_paths.channel_membership_path(channel)
    assert_redirected_to chat_paths.channel_path(channel)
    membership = channel.membership_for(@bob.id)
    assert_equal channel.messages.maximum(:id), membership.last_read_message_id
    assert_equal 0, membership.unread_count

    follow_redirect!
    assert_response :success
    assert_select ".mb-message__body", /Old public message/
    assert_select "form.mb-composer"
    assert_select "form[action=?] button", chat_paths.channel_membership_path(channel), text: "Leave channel"
    assert_select ".mb-sidebar .mb-channel-link", /follow-room/

    get host_paths.message_board_path
    assert_response :success
    assert_select ".mb-section[aria-labelledby='your-channels-heading'] .mb-card__title", "follow-room"
    assert_select ".mb-section[aria-labelledby='discover-heading'] .mb-card__title", count: 0
    assert_select ".mb-section__empty", /no other public channels/i

    assert_difference -> { channel.messages.count } => 1 do
      post chat_paths.channel_messages_path(channel), params: {message: {body: "Hello from Bob"}}
    end

    new_message = channel.messages.order(:id).last
    assert_equal @bob.id.to_s, new_message.user_id
    assert_redirected_to chat_paths.channel_path(channel, anchor: "message-#{new_message.id}")

    follow_redirect!
    assert_select ".mb-message__body", /Hello from Bob/
    assert_select ".mb-message__author", "Integration Bob"
    assert_equal new_message.id, membership.reload.last_read_message_id
  end

  test "joining a public channel twice is harmless" do
    channel = create_channel(workspace: @workspace, name: "twice", creator: @alice)
    sign_in_as @bob

    2.times { post chat_paths.channel_membership_path(channel) }

    assert_equal 1, channel.memberships.where(user_id: @bob.id.to_s).count
  end

  test "a private channel member can open and post to the channel" do
    channel = create_channel(workspace: @workspace, name: "design-crit", kind: "private", creator: @alice)
    add_member(channel, @bob)
    sign_in_as @bob

    get chat_paths.channel_path(channel)
    assert_response :success
    assert_select ".mb-channel-meta", /Private channel/
    assert_select ".mb-role-pill", count: 0

    assert_difference -> { channel.messages.count } => 1 do
      post chat_paths.channel_messages_path(channel), params: {message: {body: "Looks good to me"}}
    end
    assert_response :redirect
  end

  test "a host admin flag never bypasses private channel membership" do
    private_channel = create_channel(workspace: @workspace, name: "host-admin-cannot-see", kind: "private", creator: @alice)
    sign_in_as @carol

    get chat_paths.channel_path(private_channel)
    assert_response :not_found

    post chat_paths.channel_messages_path(private_channel), params: {message: {body: "Admin override"}}
    assert_response :not_found

    get host_paths.message_board_path
    assert_no_match "host-admin-cannot-see", response.body
  end

  test "the only member can leave and the channel remains without an admin" do
    channel = create_channel(workspace: @workspace, name: "no-required-admin", creator: @alice)
    sign_in_as @alice

    delete chat_paths.channel_membership_path(channel)

    assert_redirected_to chat_paths.channels_path
    assert_not channel.member?(@alice.id)
    assert_equal 0, channel.memberships.count
    assert MessageBoard::Channel.exists?(channel.id)
    follow_redirect!
    assert_response :success
    assert_select ".mb-flash--notice", /You left #no-required-admin/
  end

  test "a regular member can leave and the channel disappears from their sidebar" do
    channel = create_channel(workspace: @workspace, name: "leavable", creator: @alice)
    add_member(channel, @bob)
    sign_in_as @bob

    delete chat_paths.channel_membership_path(channel)

    assert_redirected_to chat_paths.channels_path
    follow_redirect!
    assert_response :success
    assert_select ".mb-flash--notice", /You left #leavable/
    assert_select ".mb-sidebar", text: /leavable/, count: 0
    assert_select ".mb-sidebar .mb-channel-link", /general/
    assert_select ".mb-sidebar__empty", count: 0
    assert_select ".mb-card__title", /leavable/
  end

  test "an archived channel is read-only and disappears from public discovery" do
    channel = create_channel(workspace: @workspace, name: "archive-me", creator: @alice)
    channel.update!(archived_at: Time.current)
    sign_in_as @alice

    get chat_paths.channel_path(channel)
    assert_response :success
    assert_select ".mb-banner", /archived/
    assert_select "form.mb-composer", count: 0

    assert_no_difference -> { channel.messages.count } do
      post chat_paths.channel_messages_path(channel), params: {message: {body: "Too late"}}
    end
    assert_redirected_to chat_paths.channel_path(channel)
    follow_redirect!
    assert_select ".mb-flash--alert", /is archived and is read-only/

    delete host_paths.logout_path
    sign_in_as @bob
    get host_paths.message_board_path
    assert_no_match "archive-me", response.body
    get chat_paths.channel_path(channel)
    assert_response :not_found
    assert_no_difference -> { channel.messages.count } do
      post chat_paths.channel_messages_path(channel), params: {message: {body: "Non-member archive post"}}
    end
    assert_response :not_found
  end

  test "joining a channel resets unread history to the latest message" do
    channel = create_channel(workspace: @workspace, name: "unread-room", creator: @alice)
    read_message = channel.messages.create!(user_id: @alice.id.to_s, body: "Before Bob joined")

    sign_in_as @bob
    post chat_paths.channel_membership_path(channel)
    get host_paths.message_board_path
    assert_select ".mb-sidebar .mb-badge", count: 0

    channel.messages.create!(user_id: @alice.id.to_s, body: "After Bob joined")
    unread_message = channel.messages.order(:id).last

    get host_paths.message_board_path
    assert_response :success
    assert_select ".mb-sidebar .mb-badge", "1"
    assert_select ".mb-sidebar .mb-channel-link.has-unread", /unread-room/

    get chat_paths.channel_path(channel)
    assert_response :success
    assert_select ".mb-timeline[data-message-board--timeline-has-unread-value='true']"
    assert_select "#mb-unread-divider + article#message-#{unread_message.id}"
    assert_select "#message-#{read_message.id} + #mb-unread-divider"
    assert_equal read_message.id, channel.membership_for(@bob.id).reload.last_read_message_id

    post chat_paths.read_channel_membership_path(channel),
      headers: {"Accept" => "text/vnd.turbo-stream.html"}
    assert_response :success
    assert_select "turbo-stream[action='replace'][target='mb-sidebar']"
    assert_equal unread_message.id, channel.membership_for(@bob.id).reload.last_read_message_id

    get host_paths.message_board_path
    assert_select ".mb-sidebar .mb-badge", count: 0
  end

  test "message content is escaped and messages survive deletion of the host user" do
    channel = create_channel(workspace: @workspace, name: "safety-room", creator: @alice)
    add_member(channel, @bob)
    channel.messages.create!(
      user_id: @alice.id.to_s,
      body: %(<script>alert("xss")</script>\n\nHello <b>bold</b> & "quoted")
    )

    sign_in_as @bob
    get chat_paths.channel_path(channel)

    assert_response :success
    assert_no_match "<script>alert", response.body
    assert_select ".mb-message__body script", count: 0
    assert_select ".mb-message__body b", count: 0
    assert_select ".mb-message__body", text: /<script>alert\("xss"\)<\/script>/
    assert_select ".mb-message__body", text: /Hello <b>bold<\/b> & "quoted"/
    assert_select ".mb-message__author", "Integration Alice"

    @alice.destroy!
    get chat_paths.channel_path(channel)

    assert_response :success
    assert_select ".mb-message__author", "Former member"
    assert_select ".mb-message__body", text: /Hello <b>bold<\/b>/
  end

  test "whitespace-only messages are rejected without creating a row" do
    channel = create_channel(workspace: @workspace, name: "validation-room", creator: @alice)
    sign_in_as @alice

    assert_no_difference -> { MessageBoard::Message.count } do
      post chat_paths.channel_messages_path(channel), params: {message: {body: "   \n  "}}
    end

    assert_redirected_to chat_paths.channel_path(channel)
    follow_redirect!
    assert_select ".mb-flash--alert", /Body can't be blank/
  end

  test "channels are isolated by the workspace resolved from the host" do
    channel = create_channel(workspace: @workspace, name: "only-in-sample", creator: @alice)
    sign_in_as @alice

    get chat_paths.channel_path(channel)
    assert_response :success

    with_workspace_key("another-workspace") do
      get chat_paths.channel_path(channel)
      assert_response :not_found

      get chat_paths.channels_path
      assert_response :success
      assert_no_match "only-in-sample", response.body

      assert_no_difference -> { MessageBoard::ChannelMembership.count } do
        post chat_paths.channel_membership_path(channel)
      end
      assert_response :not_found
    end

    get chat_paths.channel_path(channel)
    assert_response :success
  end

  test "signed out users cannot reach any engine endpoint" do
    channel = create_channel(workspace: @workspace, name: "private-after-logout", kind: "private", creator: @alice)

    get chat_paths.channels_path
    assert_redirected_to host_paths.login_path

    get chat_paths.channel_path(channel)
    assert_redirected_to host_paths.login_path

    assert_no_difference -> { MessageBoard::Message.count } do
      post chat_paths.channel_messages_path(channel), params: {message: {body: "No session"}}
      assert_redirected_to host_paths.login_path
    end
  end

  private

  def chat_paths
    MessageBoard::Engine.routes.url_helpers
  end
end
