# frozen_string_literal: true

require "test_helper"

class MessageBoardWorkspaceTest < ActiveSupport::TestCase
  test "for_host_key creates and reuses a workspace" do
    workspace = MessageBoard::Workspace.for_host_key!("acme", name: "Acme Chat")

    assert_predicate workspace, :persisted?
    assert_equal "acme", workspace.host_key
    assert_equal "Acme Chat", workspace.name
    assert_equal workspace, MessageBoard::Workspace.for_host_key!(:"acme", name: "Ignored after creation")
  end

  test "a new workspace creates a public general channel by default" do
    workspace = MessageBoard::Workspace.for_host_key!("default-channel-workspace", name: "Default Channel")

    channel = workspace.default_channel
    assert_not_nil channel
    assert_equal "general", channel.name
    assert_predicate channel, :public_channel?
    assert_equal MessageBoard::Workspace::DEFAULT_CHANNEL_CREATOR_ID, channel.created_by_id
    assert_equal 1, workspace.channels.where(name: "general").count
  end

  test "subscribing a member to the default channel is idempotent and respects leaving" do
    workspace = MessageBoard::Workspace.for_host_key!("subscribe-default-workspace", name: "Subscribe Default")
    alice = create_host_user(username: "workspace-subscribe-alice", name: "Workspace Subscribe Alice")

    membership = workspace.subscribe_default_member!(alice.id)
    assert_equal workspace.default_channel, membership.channel
    assert_equal alice.id.to_s, membership.user_id
    assert_equal membership, workspace.subscribe_default_member!(alice.id)

    workspace.default_channel.remove_membership!(membership)
    assert_not workspace.default_channel.member?(alice.id)
    assert_equal membership, workspace.subscribe_default_member!(alice.id)
    assert_not workspace.default_channel.member?(alice.id)
  end

  test "for_host_key rejects a blank key" do
    assert_raises(ArgumentError) { MessageBoard::Workspace.for_host_key!("  ") }
  end

  test "host_key is unique" do
    MessageBoard::Workspace.create!(host_key: "unique-key", name: "First")
    duplicate = MessageBoard::Workspace.new(host_key: "unique-key", name: "Second")

    assert_not duplicate.valid?
    assert_includes duplicate.errors[:host_key], "has already been taken"
  end

  test "name and host_key are required" do
    workspace = MessageBoard::Workspace.new(host_key: "", name: " ")

    assert_not workspace.valid?
    assert_includes workspace.errors[:host_key], "can't be blank"
    assert_includes workspace.errors[:name], "can't be blank"
  end
end
