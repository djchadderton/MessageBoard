# frozen_string_literal: true

require "test_helper"

class MessageBoardChannelTest < ActiveSupport::TestCase
  setup do
    @workspace = default_workspace
    @creator = create_host_user(username: "channel-creator", name: "Channel Creator")
  end

  test "channel names are normalized to lowercase hyphenated slugs" do
    channel = create_channel(workspace: @workspace, name: "  Product Design!! ", creator: @creator)

    assert_equal "product-design", channel.name
  end

  test "a blank or punctuation-only name is invalid" do
    channel = @workspace.channels.new(kind: "public", name: "!!!", created_by_id: @creator.id.to_s)

    assert_not channel.valid?
    assert_includes channel.errors[:name], "can't be blank"
  end

  test "names are unique per workspace regardless of input case" do
    create_channel(workspace: @workspace, name: "General Chat", creator: @creator)
    duplicate = @workspace.channels.new(kind: "public", name: "GENERAL CHAT", created_by_id: @creator.id.to_s)

    assert_not duplicate.valid?
    assert_includes duplicate.errors[:name], "has already been taken"
  end

  test "the same name can be used in a different workspace" do
    create_channel(workspace: @workspace, name: "Shared Room", creator: @creator)
    other_workspace = MessageBoard::Workspace.for_host_key!("second-workspace", name: "Second")
    other_channel = create_channel(workspace: other_workspace, name: "Shared Room", creator: @creator)

    assert_predicate other_channel, :persisted?
  end

  test "long names are truncated to the maximum length" do
    channel = create_channel(workspace: @workspace, name: "a" * 120, creator: @creator)

    assert_equal 80, channel.name.length
    assert_predicate channel, :valid?
  end

  test "kind must be public, private, or direct" do
    channel = @workspace.channels.new(kind: "secret", name: "secret", created_by_id: @creator.id.to_s)

    assert_not channel.valid?
    assert_includes channel.errors[:kind], "is not included in the list"
  end

  test "direct channels do not need a name but do need a dm key" do
    channel = @workspace.channels.new(kind: "direct", created_by_id: @creator.id.to_s)

    assert_not channel.valid?
    assert_includes channel.errors[:dm_key], "can't be blank"
    assert_empty channel.errors[:name]

    channel.dm_key = "digest"
    assert_predicate channel, :valid?
  end

  test "scopes separate listed, active, and discoverable channels" do
    public_channel = create_channel(workspace: @workspace, name: "public-room", creator: @creator)
    create_channel(workspace: @workspace, name: "private-room", kind: "private", creator: @creator)
    archived = create_channel(workspace: @workspace, name: "archived-room", creator: @creator)
    archived.update!(archived_at: Time.current)
    @workspace.channels.create!(kind: "direct", dm_key: "dm-1", created_by_id: @creator.id.to_s)

    assert_equal %w[archived-room general private-room public-room],
                 MessageBoard::Channel.listed.order(:name).pluck(:name)
    assert_equal %w[general private-room public-room],
                 MessageBoard::Channel.listed.active.order(:name).pluck(:name)
    assert_not_includes MessageBoard::Channel.listed.active, archived
    assert_equal [@workspace.default_channel, public_channel],
                 MessageBoard::Channel.discoverable.order(:name).to_a
  end

  test "membership helpers reflect membership and archived state" do
    channel = create_channel(workspace: @workspace, name: "helpers", creator: @creator)
    member = create_host_user(username: "channel-member", name: "Channel Member")
    add_member(channel, member)

    assert channel.member?(@creator.id)
    assert channel.member?(member.id)
    assert_not channel.member?(99_999)
    assert_not_respond_to channel, :admin?
    assert_not channel.archived?

    channel.update!(archived_at: Time.current)
    assert_predicate channel, :archived?
  end
end
