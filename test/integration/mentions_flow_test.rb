# frozen_string_literal: true

require "test_helper"

class MessageBoardMentionsFlowTest < ActionDispatch::IntegrationTest
  setup do
    @alice = create_host_user(username: "mention-flow-alice", name: "Mention Flow Alice")
    @bob = create_host_user(username: "mention-flow-bob", name: "Mention Flow Bob")
    @carol = create_host_user(username: "mention-flow-carol", name: "Mention Flow Carol")
    @workspace = default_workspace
  end

  test "tagged messages show per-channel and overall unread indicators" do
    tagged_channel = create_channel(workspace: @workspace, name: "tagged-room", creator: @alice)
    plain_channel = create_channel(workspace: @workspace, name: "plain-room", creator: @alice)
    add_member(tagged_channel, @bob)
    add_member(tagged_channel, @carol)
    add_member(plain_channel, @bob)

    direct = tagged_channel.messages.create!(
      user_id: @alice.id.to_s,
      body: "Hey @mention-flow-bob, please check this"
    )
    tagged_channel.messages.create!(user_id: @alice.id.to_s, body: "@channel standup in five")
    plain_channel.messages.create!(user_id: @alice.id.to_s, body: "No tag here")

    sign_in_as @bob
    get host_paths.message_board_path
    assert_response :success

    assert_select ".mb-sidebar__summary-item--unread .mb-sidebar__summary-count", "3"
    assert_select ".mb-sidebar__summary-item--tagged .mb-sidebar__summary-count", "@2"
    assert_select ".mb-sidebar .mb-channel-link.has-unread-mention .mb-channel-link__name", "tagged-room"
    assert_select ".mb-sidebar .mb-channel-link.has-unread-mention .mb-badge--tagged", "@2"
    assert_select ".mb-sidebar .mb-channel-link.has-unread-mention .mb-badge", count: 2
    assert_select ".mb-sidebar .mb-channel-link.has-unread .mb-channel-link__name", "plain-room"
    assert_select ".mb-sidebar .mb-badge--tagged", count: 1
    assert_select ".mb-section[aria-labelledby='your-channels-heading'] .mb-badge--tagged", "@2"

    get chat_paths.channel_path(tagged_channel)
    assert_response :success
    assert_select ".mb-message--mention", count: 2
    assert_select ".mb-message__mention", count: 2, text: "Tagged you"
    assert_select "#message-#{direct.id}.mb-message--mention .mb-mention", text: "@mention-flow-bob"
    assert_select ".mb-message__body .mb-mention--channel", text: "@channel"
    assert_select ".mb-timeline[data-controller='message-board--timeline']"
    assert_select ".mb-timeline[data-message-board--timeline-has-unread-value='true']"
    assert_select "#mb-unread-divider[role='separator'][aria-label='Unread messages']"
    assert_select "#mb-unread-divider + article#message-#{direct.id}"
    assert_select ".mb-sidebar .mb-channel-link.is-active.has-unread-mention", count: 1
    assert_nil tagged_channel.membership_for(@bob.id).last_read_message_id

    post chat_paths.read_channel_membership_path(tagged_channel),
         headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_response :success
    assert_select "turbo-stream[action='replace'][target='mb-sidebar']"
    assert_includes response.body, "mb-sidebar"
    membership = tagged_channel.membership_for(@bob.id)
    assert_equal tagged_channel.messages.maximum(:id), membership.reload.last_read_message_id

    get host_paths.message_board_path
    assert_response :success
    assert_select ".mb-sidebar__summary-item--unread .mb-sidebar__summary-count", "1"
    assert_select ".mb-sidebar__summary-item--tagged .mb-sidebar__summary-count", "@0"
    assert_select ".mb-sidebar .mb-channel-link.has-unread-mention", count: 0
    assert_select ".mb-sidebar .mb-badge--tagged", count: 0
    assert_select ".mb-sidebar .mb-channel-link.has-unread .mb-channel-link__name", "plain-room"
  end

  test "a tagged message is highlighted only for the mentioned member" do
    channel = create_channel(workspace: @workspace, name: "highlight-room", creator: @alice)
    add_member(channel, @bob)
    add_member(channel, @carol)
    channel.messages.create!(user_id: @alice.id.to_s, body: "Hey @mention-flow-bob")

    sign_in_as @carol
    get chat_paths.channel_path(channel)
    assert_response :success
    assert_select ".mb-message--mention", count: 0
    assert_select ".mb-message__mention", count: 0
    assert_select ".mb-message__body .mb-mention", text: "@mention-flow-bob"
  end

  private

  def chat_paths
    MessageBoard::Engine.routes.url_helpers
  end
end
