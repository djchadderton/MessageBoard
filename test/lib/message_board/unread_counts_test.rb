# frozen_string_literal: true

require "test_helper"

class MessageBoardUnreadCountsTest < ActiveSupport::TestCase
  setup do
    @workspace = default_workspace
    @alice = create_host_user(username: "unread-api-alice", name: "Unread Api Alice")
    @bob = create_host_user(username: "unread-api-bob", name: "Unread Api Bob")
    @channel_one = create_channel(workspace: @workspace, name: "unread-api-one", creator: @alice)
    @channel_two = create_channel(workspace: @workspace, name: "unread-api-two", creator: @alice)
    @other_channel = create_channel(workspace: @workspace, name: "unread-api-other", creator: @alice)
    add_member(@channel_one, @bob)
    add_member(@channel_two, @bob)
  end

  test "returns overall unread and tagged message counts for a user" do
    @channel_one.messages.create!(user_id: @alice.id.to_s, body: "Plain update")
    @channel_one.messages.create!(user_id: @alice.id.to_s, body: "Hey @unread-api-bob")
    @channel_two.messages.create!(user_id: @alice.id.to_s, body: "@channel check this")
    @channel_two.messages.create!(user_id: @bob.id.to_s, body: "My own message")
    @other_channel.messages.create!(user_id: @alice.id.to_s, body: "@unread-api-bob not a member")

    assert_equal({ unread: 3, tagged: 2 }, MessageBoard.unread_counts_for(@bob))
    assert_equal({ unread: 3, tagged: 2 }, MessageBoard.unread_counts_for(@bob.id))
  end

  test "reading a channel removes its pending counts" do
    @channel_one.messages.create!(user_id: @alice.id.to_s, body: "Hey @unread-api-bob")
    @channel_two.messages.create!(user_id: @alice.id.to_s, body: "Plain update")

    @channel_one.membership_for(@bob.id).mark_read!

    assert_equal({ unread: 1, tagged: 0 }, MessageBoard.unread_counts_for(@bob))
  end

  test "counts are scoped to the requested workspace" do
    other_workspace = MessageBoard::Workspace.for_host_key!("unread-api-workspace", name: "Other Workspace")
    other_channel = create_channel(workspace: other_workspace, name: "elsewhere", creator: @alice)
    add_member(other_channel, @bob)
    other_channel.messages.create!(user_id: @alice.id.to_s, body: "@unread-api-bob elsewhere")

    assert_equal({ unread: 1, tagged: 1 },
                 MessageBoard.unread_counts_for(@bob, workspace_key: "unread-api-workspace"))
    assert_equal({ unread: 0, tagged: 0 },
                 MessageBoard.unread_counts_for(@bob, workspace_key: "missing-workspace"))
    assert_equal({ unread: 0, tagged: 0 }, MessageBoard.unread_counts_for(@bob))
  end

  test "a context object can be passed to the configured workspace resolver" do
    @channel_one.messages.create!(user_id: @alice.id.to_s, body: "@unread-api-bob hello")
    previous_resolver = MessageBoard.config.workspace_key
    MessageBoard.config.workspace_key = ->(context) { context.fetch(:workspace_key) }

    assert_equal({ unread: 1, tagged: 1 },
                 MessageBoard.unread_counts_for(@bob, context: { workspace_key: @workspace.host_key }))
  ensure
    MessageBoard.config.workspace_key = previous_resolver
  end

  test "nil users are rejected" do
    assert_raises(ArgumentError) { MessageBoard.unread_counts_for(nil) }
  end
end
